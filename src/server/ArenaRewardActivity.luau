local Activity={}
local objectives={CheckpointCrossed=true,RaceCompleted=true,ObjectiveCompleted=true,ObjectiveCaptured=true,ItemCollected=true}

function Activity.new(participants)
 local entries={}
 for _,slot in participants do
  if slot.userId then
   entries[slot.id]={team=slot.team,active=0,actions=0,opponents=0,destructions=0,defeats=0,connected=true,
    actedOn={},targets={},defeatedTargets={},lives={}}
  end
 end
 return entries
end

function Activity.event(entries,config,event)
 local target=entries[event.participant]
 if objectives[event.kind] and target and target.connected and not target.abandoned then
  -- Count distinct event/marker pairs, not repeated sampling or contacts.
  local details=event.details or {}
  local marker=details.objective or details.objectiveId or details.item or details.checkpoints and details.checkpoints[1] or ""
  local key=event.kind.."/"..tostring(marker)
  if not target.actedOn[key] and target.actions<256 then target.actedOn[key]=true;target.actions+=1 end
 end
 if event.kind~="TankDamaged" and event.kind~="TankDestroyed" then return end
 local details=event.details or {}
 local attacker=entries[details.attacker]
 if not target then return end
 if event.kind=="TankDestroyed" and details.life and not target.lives[details.life] then
  target.lives[details.life]=true;target.defeats+=1
 end
 if not attacker or attacker==target or not attacker.connected or attacker.abandoned or not target.connected or target.abandoned then return end
 if attacker.team and target.team then
  if attacker.team==target.team then return end
  local relationships=config.teamRelationships and config.teamRelationships[attacker.team]
  if relationships and relationships[target.team] and relationships[target.team]~="Hostile" then return end
 end
 if not attacker.targets[event.participant] then
  attacker.targets[event.participant]=true;attacker.opponents+=1;attacker.actions+=1
 end
 if event.kind=="TankDestroyed" and not attacker.defeatedTargets[event.participant] then
  attacker.defeatedTargets[event.participant]=true;attacker.destructions+=1
 end
end

return Activity
