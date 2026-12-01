local Definitions=require("ArenaDefinitions")
local Match=require("ArenaMatch")
local Data=require("ArenaData")
local Safety=require("ArenaSpawnSafety")
local registry=Definitions.new()
local builtin=registry:editorModes()[1]
assert(builtin.mode.name=="Team Deathmatch" and builtin.mode.rules.duration==300 and builtin.mode.rules.overtime)
local runtime=assert(registry:runtime("team_deathmatch",1))
local defaults=builtin.mode.rules
local function start(overrides,respawn)
 local rules=Data.copy(defaults)
 for key,value in overrides do rules[key]=value end
 local match=Match.new({
  id="deathmatch",classification="EditorTest",rewardEligible=true,
  world={version="world_1",document={}},mode=builtin.mode,rules=rules,
  teams={alpha=2,bravo=1},participants={
   {id="pilot",kind="Player",userId=1,team="alpha",tank={name="Boomer"}},
   {id="ally",kind="Stationary",team="alpha",tank={name="Boomer"}},
   {id="enemy",kind="Bunny",team="bravo",tank={name="Rattler"}},
  },
 },{evaluate=runtime.evaluate,initialize=runtime.initialize,start=runtime.start,countdown=runtime.countdown,step=runtime.step,
  event=runtime.event,results=runtime.results,canDamage=runtime.canDamage,canFire=runtime.canFire,fired=runtime.fired},
  {cleanup=function()end,respawn=respawn})
 assert(match:start() and match.state=="Countdown")
 assert(match:step(3) and match.state=="Active")
 return match
end
local function event(match,kind,victim,attacker,cause,life,damage)
 return {matchId=match.config.id,run=match.run,round=match.round,kind=kind,participant=victim,
  details={attacker=attacker,cause=cause,life=life or 1,damage=damage}}
end
local function destroy(match,victim,attacker,cause,life)
 return match:emit(event(match,"TankDestroyed",victim,attacker,cause,life))
end
local function stat(match,id)
 return match.contextValue.state.participants[id].stats
end
assert(not runtime.validateTank({assembly={Weapon="weapon.gatling"}},nil,{manual=true,equipment="CannonOnly",bunny=true},{kind="Player"}))
assert(not runtime.validateTank({assembly={Weapon="weapon.cannon"}},nil,{manual=true,equipment="Any",bunny=false},{kind="Bunny"}))
assert(not runtime.validateRules({manual=true,respawn=true,duration=0,scoreLimit=0}))
do
 local blocked=true
 local match=start({},function() return not blocked,"Spawn occupied" end)
 assert(not match:hook("canDamage","pilot","enemy"),"spawn protection begins at Active")
 assert(match:hook("canFire","enemy"));match:hook("fired","enemy")
 assert(match:hook("canDamage","pilot","enemy"),"firing removes protection")
 assert(not match:hook("canDamage","pilot","ally"))
 assert(match:emit(event(match,"TankDamaged","enemy","pilot","Weapon",1,25)))
 assert(stat(match,"enemy").damageReceived==25 and stat(match,"pilot").damageDealt==25)
 assert(destroy(match,"ally","pilot","Weapon") and stat(match,"ally").deaths==0)
 assert(destroy(match,"enemy","pilot","Weapon") and destroy(match,"enemy","pilot","Weapon"))
 assert(match.scores.alpha==1 and stat(match,"enemy").deaths==1 and stat(match,"pilot").kills==1)
 match:step(3);assert(stat(match,"enemy").respawns==0)
 blocked=false;match:step(.5)
 assert(stat(match,"enemy").respawns==1 and not match:hook("canDamage","pilot","enemy"))
 assert(destroy(match,"enemy","pilot","Weapon",1) and stat(match,"enemy").deaths==1,"prior life events are stale")
 assert(destroy(match,"enemy",nil,"Environment",2))
 assert(stat(match,"enemy").environmentalDeaths==1 and match.scores.alpha==1)
 assert(destroy(match,"pilot","pilot","Self") and match.scores.bravo==0)
 assert(match:cancel("Returned to editor") and match.results.cancelled and not match.results.rewardEligible)
 assert(match:restart() and match.scores.alpha==0 and stat(match,"enemy").deaths==0)
end
do
 local match=start({friendlyFire=true,friendlyPenalty=2,spawnProtection=0})
 assert(match:hook("canDamage","pilot","ally"))
 assert(destroy(match,"ally","pilot","Weapon") and match.scores.alpha==-2)
 assert(stat(match,"pilot").friendlyDestructions==1 and stat(match,"pilot").kills==0)
end
do
 local match=start({scoreLimit=1,spawnProtection=0,overtime=true,overtimeLimit=3})
 assert(match:emitBatch({event(match,"TankDestroyed","enemy","pilot","Weapon"),event(match,"TankDestroyed","pilot","enemy","Weapon")}))
 assert(match.state=="Active" and match.scores.alpha==1 and match.scores.bravo==1,"simultaneous scores are evaluated together")
 match:step(3)
 assert(match.results.draw and match.results.reason=="Overtime expired")
 assert(not destroy(match,"ally","enemy","Weapon"),"completion happens once")
end
do
 local match=start({duration=1,spawnProtection=0,overtime=true})
 match:step(1)
 assert(match.state=="Active" and match.contextValue.state.overtimeAt)
 assert(destroy(match,"enemy","pilot","Weapon"))
 assert(match.results.winnerTeam=="alpha" and match.results.reason=="Sudden death")
end
do
 local match=start({duration=1,spawnProtection=0,overtime=false})
 match:step(1)
 assert(match.results.draw and match.results.reason=="Time limit")
end
do
 local match=start({duration=0,respawn=false,spawnProtection=0})
 assert(destroy(match,"enemy",nil,"Environment"))
 assert(match.results.winnerTeam=="alpha" and match.results.reason=="Team elimination" and match.scores.alpha==0)
end
do
 local match=start({duration=0,scoreLimit=1,spawnProtection=0})
 assert(destroy(match,"enemy","pilot","Weapon"))
 assert(match.results.reason=="Score limit" and not match.results.rewardEligible)
end
do
 local slot={tank={assembly=require("VehicleAssemblies").Boomer}}
 local pose={x=0,y=0,z=0}
 local settings={width=200,depth=200}
 assert(Safety.clear(slot,pose,settings,nil,{}))
 local occupied={state={tankType="Rattler",health=100,position=Vector3.new(3,0,0)}}
 assert(not Safety.clear(slot,pose,settings,nil,{occupied}))
 occupied.state.health=0
 assert(Safety.clear(slot,pose,settings,nil,{occupied}))
 assert(not Safety.clear(slot,{x=98,y=0,z=0},settings,nil,{}))
end
print("Arena Team Deathmatch rules, combat attribution, protection, respawn, completion and isolation passed")
