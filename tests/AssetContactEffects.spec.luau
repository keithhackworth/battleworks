local Effects=require("AssetContactEffects")
local Runtime=require("AssetContactRuntime")
local Contacts=require("VehicleContacts")
local Match=require("ArenaMatch")
local Definitions=require("ArenaDefinitions")
local Sessions=require("ArenaTestSessions")
local Data=require("ArenaData")

assert(Effects.blocks({solid=true}) and not Effects.blocks({solid=false}))
assert(not Effects.blocks({solid=true,contactEffects={force="None"}}))
assert(not pcall(Effects.validate,{unit="Percent",amount=101}))
assert(not pcall(Effects.validate,{points=2}))
assert(not pcall(Effects.validate,{teams={"alpha","alpha"}}))
assert(Effects.accepts(Effects.validate({}),nil))
assert(not Effects.accepts(Effects.validate({teams={"alpha"}}),"bravo"))

local periodic=Effects.validate({damage="Fixed",unit="Percent",amount=10,frequency="Periodic",interval=.5})
local timer={}
assert(Effects.damage(periodic,timer,true,1,.02,0,200)==20)
assert(Effects.damage(periodic,timer,false,1.4,.02,0,200)==0)
assert(Effects.damage(periodic,timer,false,1.5,.02,0,200)==20)
local impact=Effects.validate({damage="Impact",amount=20,impactSpeed=8})
assert(Effects.damage(impact,{},true,0,.02,8,100)==0)
assert(Effects.damage(impact,{},true,0,.02,18,100)==20)
assert(Effects.damage(Effects.validate({damage="Destroy"}),{},true,0,.02,0,200)==200)

for _,frequency in {"Contact","Attempt","Deployment","Cooldown"} do
 local config=Effects.validate({force="None",damage="None",scoreFrequency=frequency,scoreTeam="alpha",points=2,scoreCooldown=1})
 local tracker={}
 assert(Effects.score(config,tracker,true,1,1,0))
 assert(not Effects.score(config,tracker,false,1,1,.5))
 local changed=Effects.score(config,tracker,frequency=="Contact",2,2,1)
 assert(changed)
end
assert(not Effects.score(Effects.validate({scoreFrequency="Attempt",scoreTeam="alpha",points=1}),{},true,nil,1,0))

local oldNew,oldAngles=CFrame.new,CFrame.Angles
local frameMeta={}
local function frame(position,yaw)
 return setmetatable({Position=position,yaw=yaw,RightVector=Vector3.new(math.cos(yaw),0,-math.sin(yaw)),
  UpVector=Vector3.new(0,1,0),LookVector=Vector3.new(-math.sin(yaw),0,-math.cos(yaw))},frameMeta)
end
function frameMeta.__mul(a,b) return frame(a:PointToWorldSpace(b.Position),a.yaw+b.yaw) end
frameMeta.__index={
 PointToWorldSpace=function(self,p)return self.Position+self.RightVector*p.X+self.UpVector*p.Y-self.LookVector*p.Z end,
 ToObjectSpace=function(self,other)
  local d=other.Position-self.Position
  return frame(Vector3.new(d:Dot(self.RightVector),d.Y,-d:Dot(self.LookVector)),other.yaw-self.yaw)
 end,
}
CFrame.new=function(position)return frame(position,0)end
CFrame.Angles=function(_,yaw)return frame(Vector3.zero,yaw)end
local function model(position,yaw)
 return {Parent=true,pivot=frame(position,yaw or 0),GetPivot=function(self)return self.pivot end}
end
local function body(old,position,velocity)
 return {id="tank",halfX=.5,halfZ=.5,bottom=0,top=1,
  state={position=position,motionStepStart=old,yaw=0,health=100,maxHealth=100,linearVelocity=velocity or Vector3.zero}}
end
local runtime=Runtime.new()
local flame=model(Vector3.new(0,.5,0))
runtime:add("flame",flame,flame.pivot,Vector3.new(3,3,3),
 {damage="Continuous",amount=60,force="None",teams={"alpha"},visual="Flash"})
runtime:begin()
local moving=body(Vector3.new(-10,0,0),Vector3.new(10,0,0),Vector3.new(30,0,0))
local entries=0
runtime:step(moving,"alpha",0,1/60,function(asset,_,began,damage)
 assert(asset.id=="flame" and began and math.abs(damage-1)<1e-6)
 entries+=1
end)
assert(entries==1 and moving.state.position.X==10 and moving.state.linearVelocity.X==30,"A swept trigger damages without blocking or impulse")
runtime:step(moving,"bravo",1/60,1/60,function()error("Wrong team touched hazard")end)

local hammer=Runtime.new()
local solid=model(Vector3.zero)
hammer:add("hammer",solid,solid.pivot,Vector3.new(6,3,3),{damage="None",force="Amplified",knockback=20},{solid=true})
hammer:begin()
local tank=body(Vector3.zero,Vector3.zero)
for speed=10,30,10 do
 Runtime.observe(tank,{contactAsset="hammer"},Vector3.zero,Vector3.new(1,0,0),speed)
end
local count=0
hammer:step(tank,nil,1,.02,function(_,hit,began,damage)
 assert(hit.speed==30 and began and damage==0)
 count+=1
end)
assert(count==1 and tank.state.linearVelocity.X==20,"Compound contacts aggregate and knock back once with damage disabled")
hammer:step(tank,nil,1.02,.02,function(_,_,began,damage)assert(not began and damage==0)end)
assert(tank.state.linearVelocity.X==20)
hammer.assets.hammer.config.damage="Fixed"
local shielded=body(Vector3.zero,Vector3.zero)
Runtime.observe(shielded,{contactAsset="hammer"},Vector3.zero,Vector3.new(1,0,0),0)
hammer:step(shielded,nil,1,.02,function(_,_,began,damage)
 assert(began and damage==0)
end,false)
assert(shielded.state.linearVelocity.X==20,"The environmental damage gate does not disable knockback")
local rammer={vehicleDamage=true}
local victim={vehicleDamage=false}
Runtime.observe(victim,rammer,Vector3.zero,Vector3.new(1,0,0),30)
assert(victim.collisionSpeed==nil)
victim.vehicleDamage=true
Runtime.observe(victim,rammer,Vector3.zero,Vector3.new(1,0,0),30)
Runtime.observe(victim,rammer,Vector3.zero,Vector3.new(1,0,0),12)
assert(victim.collisionSpeed==30,"The vehicle damage channel keeps the strongest vehicle impact independently")


local movers=Runtime.new()
local press=model(Vector3.new(-5,.5,0))
movers:add("press",press,press.pivot,Vector3.new(1,1,1),{damage="Impact",impactSpeed=1,amount=10,force="None"})
movers:begin()
press.pivot=frame(Vector3.new(5,.5,0),0)
movers:step(body(Vector3.zero,Vector3.zero),"alpha",0,.05,function(_,hit,began,damage)
 assert(began and hit.speed>100 and damage>0)
 count+=1
end)
assert(count==2,"A translating trigger strikes a stationary tank")
local sweep=Runtime.new()
local blade=model(Vector3.new(0,.5,0),-.1)
sweep:add("blade",blade,blade.pivot,Vector3.new(20,1,.5),{damage="Impact",impactSpeed=1,amount=10,force="None"})
sweep:begin()
blade.pivot=frame(Vector3.new(0,.5,0),.1)
local atTip=Vector3.new(8,0,-.9)
sweep:step(body(atTip,atTip),"alpha",0,.05,function(_,hit,began,damage)
 assert(began and hit.speed>1 and damage>0)
 count+=1
end)
assert(count==3,"A rotating asset transfers relative contact velocity to a stationary tank")
CFrame.new,CFrame.Angles=oldNew,oldAngles

local registry=Definitions.new()
local mode=registry:editorModes()[1].mode
local rules=Data.copy(mode.rules)
rules.contactDamage=false;rules.weaponDamage=false;rules.collisionDamage=true
local match=Match.new({id="contact_fixture",classification="EditorTest",world={version="r1",document={objects={
 {id="hammer",contactEffects={damage="None",force="Amplified",points=2,scoreTeam="alpha",scoreFrequency="Deployment"}},
}}},mode=mode,rules=rules,teams={alpha=1,bravo=1},participants={
 {id="first",team="alpha",kind="Player",userId=1,tank={}},
 {id="second",team="bravo",kind="Player",userId=2,tank={}},
}},registry:runtime(mode.implementation,mode.implementationVersion),{cleanup=function()end})
assert(match:start() and match:step(3))
local sessions=Sessions.new({})
sessions.matches[match.config.id]=match
assert(sessions:gameplayRules(match.config.id).contactDamage==false)
assert(not sessions:combat({matchId=match.config.id,participant="second"},{arenaMatchId=match.config.id,arenaParticipant="first"}))
assert(sessions:canFire({arenaMatchId=match.config.id,arenaParticipant="first"}),"Weapon activation stays independent of damage")
local function score(life)
 return match:emit({matchId=match.config.id,run=match.run,round=match.round,kind="AssetContacted",participant="first",
  details={assetId="hammer",began=true,life=life,points=9000}})
end
assert(score(1) and score(1) and match.scores.alpha==2,"Only the pinned points are credited once per deployment")
assert(score(2) and match.scores.alpha==4,"New deployment can credit with contact damage disabled")
local raceMode=Data.copy(mode)
raceMode.objectiveRequirements={{id="course",name="Route",capability="Checkpoint",cardinality="Route"}}
raceMode.goals={{id="race",kind="ReachCheckpoints",name="Finish",description="",scope="EachParticipant",parameters={},objectives={"course"},endsMatch=true}}
raceMode=registry:normalize(raceMode)
local race=Match.new({id="contact_race",classification="EditorTest",world={version="r1",document={objects={
 {id="penalty",contactEffects={checkpointReset=true,scoreTeam="bravo",points=3,scoreFrequency="Attempt",force="None"}},
}}},mode=raceMode,rules=rules,teams={alpha=1,bravo=1},objectives={course={"start","finish"}},participants={
 {id="first",team="alpha",kind="Player",userId=1,tank={}},
 {id="second",team="bravo",kind="Player",userId=2,tank={}},
}},registry:runtime(mode.implementation,mode.implementationVersion),{cleanup=function()end})
assert(race:start() and race:step(3))
local function racing(kind,details)
 assert(race:emit({matchId=race.config.id,run=race.run,round=race.round,kind=kind,participant="first",details=details}))
end
racing("AssetContacted",{assetId="penalty",began=true,life=1})
assert(race.scores.bravo==0,"No checkpoint attempt is available before the starting gate")
racing("CheckpointCrossed",{checkpoint="start"})
racing("AssetContacted",{assetId="penalty",began=true,life=1})
racing("CheckpointCrossed",{checkpoint="finish"})
assert(race.state=="Active" and race.scores.bravo==3,"The same contact resets incomplete progress without undoing team points")
racing("CheckpointCrossed",{checkpoint="start"})
racing("AssetContacted",{assetId="penalty",began=false,life=1})
racing("AssetContacted",{assetId="penalty",began=false,life=1})
assert(race.scores.bravo==6,"A new checkpoint attempt earns one additional credit")

print("Contact Effects damage, physical response, swept movers and independent Arena scoring passed")
