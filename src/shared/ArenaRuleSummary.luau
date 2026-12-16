-- Player-facing descriptions of rules that affect how to play.
local Summary={}
local equipment={CannonOnly="Cannons only",GatlingOnly="Gatling guns only"}

function Summary.lines(rules,mode)
 rules=rules or {}
 local lines={}
 if rules.raceEnabled then
  table.insert(lines,if (rules.raceLaps or 1)>1 then "Complete "..rules.raceLaps.." laps" else "Reach the finish through the checkpoints")
 end
 local objectives={}
 if mode then
  for _,list in {mode.goals or {},mode.objectiveRequirements or {}} do
   for _,objective in list do
    if objective.name and objective.name~="" and not objectives[objective.name] then
     objectives[objective.name]=true
     table.insert(lines,objective.name)
     if #lines>=4 then break end
    end
   end
   if #lines>=4 then break end
  end
 end
 if rules.weapons==false then table.insert(lines,"Weapons disabled")
 elseif equipment[rules.equipment] then table.insert(lines,equipment[rules.equipment]) end
 if rules.weaponDamage==false and rules.weapons~=false then table.insert(lines,"Weapon damage disabled") end
 if rules.manual==false then table.insert(lines,"Bunny control required")
 elseif rules.bunny==false then table.insert(lines,"Manual control only") end
 if (rules.duration or 0)>0 then table.insert(lines,rules.duration.." second time limit") end
 if (rules.scoreLimit or 0)>0 then table.insert(lines,rules.scoreLimit.." point target") end
 return lines
end

return Summary
