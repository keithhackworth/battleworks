local Destruction={}

local function relation(ctx,attacker,victim)
 if not attacker.team and not victim.team then return "Hostile" end
 return ctx.relationship(attacker.team,victim.team)
end

function Destruction.canCredit(ctx,attacker,victim)
 if not attacker or attacker==victim then return false end
 local relationship=relation(ctx,attacker,victim)
 return relationship=="Hostile" or (relationship=="Allied" and ctx.config.rules.friendlyFire==true)
end

function Destruction.remember(ctx,victim,attacker,damage)
 if damage>0 and Destruction.canCredit(ctx,attacker,victim) then
  victim.lastAttacker={id=attacker.id,time=ctx.view().time}
 end
end

function Destruction.resolve(ctx,participants,victim,details)
 local rules=ctx.config.rules
 local id,method=details.attacker,"Direct"
 if details.cause=="Self" or (details.cause=="Weapon" and id==victim.id) then return "Self" end
 if details.cause=="Environment" then
  if not rules.environmentKills then return "Environment" end
  local last=victim.lastAttacker
  if details.collapse then
   id,method=details.collapse.attacker,"Support lost"
  elseif rules.environmentLastAttacker and last and (rules.environmentCreditWindow or 0)>0
   and ctx.view().time-last.time<=rules.environmentCreditWindow then
   id,method=last.id,"Last attacker"
  else
   return "Environment"
  end
 elseif details.cause~="Weapon" then
  return "Unknown"
 end
 local attacker=id and participants[id]
 if not Destruction.canCredit(ctx,attacker,victim) then
  return if details.cause=="Environment" then "Environment" else "Unknown"
 end
 local friendly=relation(ctx,attacker,victim)=="Allied"
 return if details.cause=="Environment" then "Environment" elseif friendly then "Friendly" else "Hostile",
  {kind="DestructionAttributed",participant=id,victim=victim.id,team=attacker.team,friendly=friendly,
   environmental=details.cause=="Environment",source=details.source,method=method}
end

-- Capture only the support that was under this life when its collider vanished.
function Destruction.supportLost(tank,assetId,source,now)
 local state=tank.state
 if tank.arenaMatchId~=source.matchId or state.health<=0 or state.supportAsset~=assetId or state.deepWaterRemaining then return end
 if not tank.supportLoss then
  tank.supportLoss={assetId=assetId,attacker=source.participant,time=now}
 end
end

function Destruction.supportCause(tank,now,outside)
 local cause=tank.supportLoss
 if not cause then return nil end
 local state=tank.state
 if now-cause.time>6 or (not outside and not state.deepWaterRemaining and (state.lift or 0)<=.001) then
  tank.supportLoss=nil
  return nil
 end
 return cause
end

return Destruction
