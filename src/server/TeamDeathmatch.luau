local BusLimits=require(game.ReplicatedStorage.Shared.ArenaBusLimits)
local Destruction=require(script.Parent.ArenaDestruction)
local DamagePolicy=require(game.ReplicatedStorage.Shared.ArenaDamagePolicy)
local Deathmatch={}
local function player(ctx,id) return ctx.state.participants[id] end
local function time(ctx) return ctx.view().roundTime end

function Deathmatch.validateRules(rules)
 if not rules.manual and not rules.bunny then return false,"Allow at least one control method" end
 if rules.raceEnabled then return true end
 if rules.duration==0 and rules.respawn and rules.scoreLimit==0 then
  return false,"Set a time limit, configure a score limit, or disable respawns for elimination"
 end
 return true
end

function Deathmatch.validateTank(tank,_,rules,slot)
 if slot.kind=="Player" and not rules.manual and (not rules.bunny or not tank.source) then return false,"Select a tank with a compatible Bunny program for automatic control" end
 if slot.kind=="Bunny" and not rules.bunny then return false,"Bunny participants are disabled" end
 local weapon=tank.assembly.Weapon
 if rules.equipment=="CannonOnly" and weapon~="weapon.cannon" then return false,"This match requires a cannon" end
 if rules.equipment=="GatlingOnly" and weapon~="weapon.gatling" then return false,"This match requires a Gatling weapon" end
 return BusLimits.validate(tank.hardware,rules)
end

function Deathmatch.validateParticipants(participants,rules)
 if rules and rules.raceEnabled then return #participants>0 end
 local teams={}
 for _,slot in participants do if slot.team then teams[slot.team]=true end end
 local first=next(teams)
 return (first~=nil and next(teams,first)~=nil),"Assign participants to at least two teams"
end

function Deathmatch.initialize(ctx)
 assert(Deathmatch.validateParticipants(ctx.config.participants,ctx.config.rules))
 ctx.state.participants={}
 for _,slot in ctx.config.participants do
  ctx.state.participants[slot.id]={id=slot.id,team=slot.team,label=slot.id.." / "..(slot.tank.name or slot.id),life=1,alive=true,protection=0,stats={
   kills=0,deaths=0,friendlyDestructions=0,environmentalDeaths=0,environmentalKills=0,selfDestructions=0,damageDealt=0,damageReceived=0,respawns=0,
  }}
 end
 ctx.present({objective=if ctx.config.rules.raceEnabled then "Follow the race course" else "Destroy opposing tanks"})
end

function Deathmatch.raceRespawned(ctx,id)
 local participant=player(ctx,id)
 participant.life+=1
 participant.alive=true
 participant.protection=0
end

function Deathmatch.countdown() return 3 end

local function protect(ctx,id,p)
 local duration=ctx.config.rules.spawnProtection
 p.protection=time(ctx)+duration
 if duration>0 then ctx.note("SpawnProtection",{participant=id,active=true,duration=duration}) end
end

function Deathmatch.start(ctx)
 for id,p in ctx.state.participants do protect(ctx,id,p) end
 Deathmatch.step(ctx)
end

function Deathmatch.canControl(ctx,_,mode)
 if mode=="Auto" then return ctx.config.rules.bunny end
 return ctx.config.rules.manual
end

function Deathmatch.canDamage(ctx,attacker,victim)
 local a,b=player(ctx,attacker),player(ctx,victim)
 if not a or not b or not b.alive then return false end
 local reason
 if b.protection>time(ctx) then reason="Spawn protection"
 else
  local relationship=if not a.team and not b.team then "Hostile" else ctx.relationship(a.team,b.team)
  local category=if attacker==victim then "Self" elseif relationship=="Allied" then "Friendly" else "Opponents"
  local policy=DamagePolicy.permits(DamagePolicy.choice(ctx.config,a.team,"projectileTanks"),category)
  if policy==false then reason="Projectile damage policy"
  elseif policy==nil and attacker~=victim then
   if relationship=="Neutral" then reason="Neutral participant"
   elseif relationship=="Allied" and not ctx.config.rules.friendlyFire then reason="Friendly fire disabled" end
  end
 end
 if reason then
  ctx.note("IgnoredCombat",{attacker=attacker,participant=victim,reason=reason})
  return false
 end
 return true
end

function Deathmatch.canFire(ctx,id)
 local p=player(ctx,id)
 return ctx.config.rules.weapons and p~=nil and p.alive
end

function Deathmatch.fired(ctx,id)
 local p=player(ctx,id)
 if p and p.protection>time(ctx) then
  p.protection=0
  ctx.note("SpawnProtection",{participant=id,active=false,reason="Fired a weapon"})
 end
end

function Deathmatch.event(ctx,event)
 if event.kind~="TankDestroyed" and event.kind~="TankDamaged" then return end
 local p=player(ctx,event.participant)
 local details=event.details or {}
 local attacker=details.attacker and player(ctx,details.attacker)
 if not p or not p.alive or (details.life and details.life~=p.life) then
  ctx.note("IgnoredCombat",{kind=event.kind,participant=event.participant,reason="Duplicate or expired tank life"})
  return
 end
 local selfDamage=details.attacker==event.participant
 local relationship=attacker and (if not attacker.team and not p.team then "Hostile" else ctx.relationship(attacker.team,p.team))
 local friendly=relationship=="Allied" and not selfDamage
 local explicit=attacker and DamagePolicy.permits(DamagePolicy.choice(ctx.config,attacker.team,"projectileTanks"),
  if selfDamage then "Self" elseif friendly then "Friendly" else "Opponents")
 if details.cause=="Weapon" and explicit~=true and (relationship=="Neutral" or (friendly and not ctx.config.rules.friendlyFire)) then
  ctx.note("IgnoredCombat",{participant=event.participant,reason=if relationship=="Neutral" then "Neutral participant" else "Friendly fire disabled"})
  return
 end
 if event.kind=="TankDamaged" then
  local damage=details.damage or 0
  p.stats.damageReceived+=damage
  if attacker and not selfDamage then attacker.stats.damageDealt+=damage end
  if details.cause=="Weapon" then Destruction.remember(ctx,p,attacker,damage) end
  return
 end
 local classification,credit=Destruction.resolve(ctx,ctx.state.participants,p,details)
 if credit and credit.environmental and ctx.environmentalCreditSuppressed
  and ctx.environmentalCreditSuppressed(event.participant,details.life or p.life) then
  ctx.note("EnvironmentalCreditSuppressed",{participant=event.participant,life=details.life})
  credit=nil
 end
 p.lastAttacker=nil
 p.alive=false
 if p.protection>0 then ctx.note("SpawnProtection",{participant=event.participant,active=false,reason="Destroyed"}) end
 p.protection=0
 p.stats.deaths+=1
 if classification=="Environment" then p.stats.environmentalDeaths+=1 end
 if classification=="Self" then p.stats.selfDestructions+=1 end
 ctx.note("DestructionResolved",{participant=event.participant,classification=classification,source=details.source,
  credited=credit and credit.participant,method=credit and credit.method,assetId=details.collapse and details.collapse.assetId})
 if credit then
  local stats=player(ctx,credit.participant).stats
  if credit.friendly then stats.friendlyDestructions+=1
  else
   stats.kills+=1
   if credit.environmental then stats.environmentalKills+=1 end
  end
  ctx.goalEvent(credit)
 end
 if ctx.config.rules.respawn and not ctx.config.rules.raceEnabled then
  p.respawnAt=time(ctx)+ctx.config.rules.respawnDelay
  ctx.status(event.participant,"Awaiting respawn")
 else ctx.status(event.participant,"Eliminated") end
end

function Deathmatch.step(ctx)
 if ctx.config.rules.raceEnabled then return end
 local now=time(ctx)
 local stats,status={},{ }
 for id,p in ctx.state.participants do
  if p.respawnAt and now>=p.respawnAt then
   local success,reason=ctx.respawn(id)
   if success then
    p.alive=true;p.life+=1;p.stats.respawns+=1;p.respawnAt=nil
    ctx.status(id,"Deployed")
    ctx.note("TankRespawned",{participant=id,life=p.life,team=p.team})
    protect(ctx,id,p)
   else
    p.respawnAt=now+.5
    ctx.note("RespawnDeferred",{participant=id,reason=reason or "No clear spawn"})
   end
  end
  if p.protection>0 and now>=p.protection then
   p.protection=0
   ctx.note("SpawnProtection",{participant=id,active=false,reason="Expired"})
  end
  stats[p.label]={Kills=p.stats.kills,Deaths=p.stats.deaths}
  if p.respawnAt then status[p.label]="Respawn in "..math.ceil(math.max(0,p.respawnAt-now)).."s"
  elseif p.protection>0 then status[p.label]="Spawn protection "..math.ceil(p.protection-now).."s"
  elseif not p.alive then status[p.label]="Eliminated" end
 end
 if ctx.state.overtimeAt then status.Overtime="Sudden death" end
 local rules=ctx.config.rules
 local deadline=if ctx.state.overtimeAt then ctx.state.overtimeAt+rules.overtimeLimit else if rules.duration>0 then rules.duration else nil
 ctx.present({objective="Destroy opposing tanks",remaining=deadline and math.max(0,deadline-now),stats=stats,status=status})
end

local function finish(ctx,winner,reason)
 ctx.note("Completion",{winner=winner,reason=reason})
 return {kind="Match",result={winnerTeam=winner,draw=winner==nil,reason=reason,duration=time(ctx)}}
end

function Deathmatch.evaluate(ctx)
 local rules=ctx.config.rules
 if not rules.respawn then
  local alive={}
  for _,p in ctx.state.participants do if p.alive then alive[p.team]=true end end
  local team=next(alive)
  if not team or not next(alive,team) then return finish(ctx,team,"Team elimination") end
 end
 local winner,highest,tied=nil,-math.huge,false
 for team,score in ctx.view().scores do
  if score>highest then winner,highest,tied=team,score,false
  elseif score==highest then tied=true end
 end
 if tied then winner=nil end
 local now=time(ctx)
 if ctx.state.overtimeAt then
  if winner then return finish(ctx,winner,"Sudden death") end
  if now>=ctx.state.overtimeAt+rules.overtimeLimit then return finish(ctx,nil,"Overtime expired") end
  return
 end
 local reason=if rules.scoreLimit>0 and highest>=rules.scoreLimit then "Score limit"
  elseif rules.duration>0 and now>=rules.duration then "Time limit" else nil
 if reason then
  if winner or not rules.overtime then return finish(ctx,winner,reason) end
  ctx.state.overtimeAt=now
  ctx.note("Overtime",{reason=reason})
 end
end

function Deathmatch.results(ctx)
 local stats={}
 for id,p in ctx.state.participants do stats[p.label]=p.stats end
 return stats
end
return Deathmatch
