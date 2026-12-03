local Policy={}
Policy.tanks={"Default","None","Any","Opponents","Friendly","Self"}
Policy.assets={"Default","None","Any","Objective","NonObjective"}

function Policy.teamSlot(config,team)
 if not team then return nil end
 local order=config.teamOrder
 if not order then
  order={}
  for id in config.teams or {} do table.insert(order,id) end
  table.sort(order)
 end
 local index=table.find(order,team)
 return if index==1 then "TeamA" elseif index==2 then "TeamB" else nil
end

function Policy.choice(config,team,id)
 local slot=Policy.teamSlot(config,team)
 local rules=config.rules
 local selected=slot and rules[id..slot]
 return if selected and selected~="" and selected~="Default" then selected else rules[id] or "Default"
end

function Policy.assetIsObjective(config,id,group)
 for _,requirement in config.mode.objectiveRequirements or {} do
  if requirement.capability=="Destructible" and (not group or group=="" or requirement.id==group) and table.find((config.objectives or {})[requirement.id] or {},id) then return true end
 end
 return false
end

function Policy.permits(choice,category)
 if choice=="Default" then return nil end
 return choice=="Any" or choice==category
end

function Policy.turret(config,team)
 local suffix=Policy.teamSlot(config,team)
 local rules=config.rules
 if not suffix or not rules["turretTeamOverride"..suffix] then return rules end
 return {
  turretLevelMinimum=rules["turretLevelMinimum"..suffix],
  turretOverrideMaximum=rules["turretOverrideMaximum"..suffix],
  turretMaximumElevation=rules["turretMaximumElevation"..suffix],
 }
end

return Policy
