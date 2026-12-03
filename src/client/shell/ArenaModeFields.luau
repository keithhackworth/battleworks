local Catalog=require(game.ReplicatedStorage.Shared.ComponentCatalog)
local BusLimits=require(game.ReplicatedStorage.Shared.ArenaBusLimits)
local Data=require(game.ReplicatedStorage.Shared.ArenaData)
local Fields={}
Fields.categories={"General","Teams & Players","Combat & Equipment","Goals","Racing","Match Rules","Respawning","World Selection"}
Fields.general={"name","description","instructions","thumbnail","enabled"}
Fields.labels={name="Display name",description="Description",instructions="Player instructions",
 thumbnail="Roblox thumbnail asset ID",enabled="Game mode enabled",formats="Supported competition formats",selection="World selection"}
local groups={
 ["Teams & Players"]={"manual","bunny"},
 ["Combat & Equipment"]={"weapons","equipment","friendlyFire","turretLevelMinimum","turretOverrideMaximum","turretMaximumElevation"},
 Goals={"enemyScore","friendlyPenalty","environmentKills","environmentPoints","environmentLastAttacker","environmentCreditWindow"},
 ["Match Rules"]={"duration","scoreLimit","overtime","overtimeLimit"},
 Respawning={"respawn","respawnDelay","spawnProtection"},
}
local details={
 manual={"Allow manual player control","Players drive and aim their tanks directly."},
 bunny={"Allow Bunny program control","A validated Bunny program operates the tank."},
 weapons={"Weapons enabled"},equipment={"Allowed weapons",nil,"weapons"},
 friendlyFire={"Friendly fire"},
 turretLevelMinimum={"Limit turret depression to 0°","The turret cannot aim below the chassis plane."},
 turretOverrideMaximum={"Override maximum turret elevation","Keep the installed tank’s upper limit when off."},
 turretMaximumElevation={"Maximum turret elevation","Applies when the maximum override is enabled.","turretOverrideMaximum","degrees"},
 enemyScore={"Enemy destruction points"},
 environmentKills={"Environmental kill scoring","Credits supported hazards when a participant caused the death."},
 environmentPoints={"Environmental destruction points","Points for an attributed hostile environmental kill.", "environmentKills"},
 environmentLastAttacker={"Credit last attacker","Uses recent tank damage when the hazard has no confirmed cause.", "environmentKills"},
 environmentCreditWindow={"Last-attacker window","Maximum time between damage and death.", "environmentLastAttacker","sec"},
 friendlyPenalty={"Friendly destruction penalty",nil,"friendlyFire"},
 duration={"Match duration","0 allows unlimited time.",nil,"sec"},
 scoreLimit={"Score limit","0 leaves the score unlimited."},
 overtime={"Sudden-death overtime"},
 overtimeLimit={"Overtime duration limit",nil,"overtime","sec"},
 respawn={"Respawning enabled"},
 respawnDelay={"Respawn delay","Time to wait before returning after destruction.","respawn","sec"},
 spawnProtection={"Spawn protection","Protection granted after spawning. Firing ends protection.","respawn","sec"},
}

for _,category in BusLimits.categories do
 table.insert(groups["Combat & Equipment"],category.rule)
 details[category.rule]={category.label.." bus maximum","100% keeps the normal bus budget. 0% disables allocation.",nil,"%"}
end

for _,suffix in {"","TeamA","TeamB"} do
 for _,key in {"projectileTanks","projectileAssets","projectileObjectiveGroup","collisionTanks","collisionAssets","collisionObjectiveGroup","environmentTanks"} do
  local id=key..suffix
  table.insert(groups["Combat & Equipment"],id);details[id]={}
 end
 if suffix~="" then
  for _,key in {"turretTeamOverride","turretLevelMinimum","turretOverrideMaximum","turretMaximumElevation"} do
   local id=key..suffix
   table.insert(groups["Combat & Equipment"],id)
   details[id]={nil,nil,if key=="turretTeamOverride" then nil elseif key=="turretMaximumElevation" then "turretOverrideMaximum"..suffix else "turretTeamOverride"..suffix}
  end
 end
end

local function readable(id)
 local text=id:gsub("(%l)(%u)","%1 %2"):gsub("[_-]"," "):lower()
 return text:sub(1,1):upper()..text:sub(2)
end
function Fields.label(id,rule)
 return (if id=="team_deathmatch" then "Team Deathmatch" else nil) or Fields.labels[id] or (details[id] and details[id][1]) or (rule and rule.label) or readable(id)
end
function Fields.detail(id,rule)
 local info=details[id]
 return (info and info[2]) or (rule and rule.description),info and info[4]
end
function Fields.rules(category,schema)
 local list={}
 for _,id in groups[category] or {} do if schema[id] then table.insert(list,id) end end
 if category=="Racing" then
  if schema.raceEnabled then table.insert(list,"raceEnabled") end
  local racing={}
  for id in schema do if id~="raceEnabled" and id:sub(1,4)=="race" then table.insert(racing,id) end end
  table.sort(racing)
  for _,id in racing do table.insert(list,id) end
 end
 if category=="Match Rules" then
  local extra={}
  for id in schema do
   if not details[id] and id:sub(1,4)~="race" then table.insert(extra,id) end
  end
  table.sort(extra)
  for _,id in extra do table.insert(list,id) end
 end
 return list
end
function Fields.category(id,schema)
 if id=="goals" or id=="goalComposition" or id=="goalOutcome" or id=="competitiveRecords" or id=="objectiveRequirements" then return "Goals" end
 if id=="formats" then return "Teams & Players" end
 if id=="selection" then return "World Selection" end
 if table.find(Fields.general,id) then return "General" end
 for _,name in Fields.categories do
  if table.find(Fields.rules(name,schema),id) then return name end
 end
end
function Fields.value(mode,id,rule)
 if mode.rules[id]~=nil then return mode.rules[id] end
 return rule and rule.default
end
function Fields.permission(mode,id,rule,host)
 local list=if host then mode.privateOverrides else mode.worldOverrides
 if list then return table.find(list,id)~=nil end
 return not host and rule.worldOverride==true
end
function Fields.setPermission(mode,schema,id,host,enabled)
 local key=if host then "privateOverrides" else "worldOverrides"
 local list=mode[key]
 if not list then
  list={}
  if not host then for ruleId,rule in schema do if rule.worldOverride then table.insert(list,ruleId) end end end
  mode[key]=list
 end
 local index=table.find(list,id)
 if enabled and not index then table.insert(list,id)
 elseif not enabled and index then table.remove(list,index) end
 table.sort(list)
end
function Fields.available(mode,schema,id)
 local parent=if id~="raceEnabled" and id:sub(1,4)=="race" then "raceEnabled" else details[id] and details[id][3]
 local rule=parent and schema[parent]
 return not rule or (Fields.available(mode,schema,parent) and (Fields.value(mode,parent,rule)==true
  or Fields.permission(mode,parent,rule,true) or Fields.permission(mode,parent,rule,false)))
end
function Fields.option(id,value)
 if id=="equipment" then
  if value=="Any" then return "Any compatible weapon" end
  local equipmentId=({CannonOnly="weapon.cannon",GatlingOnly="weapon.gatling"})[value] or value
  if Catalog[equipmentId] then return Catalog[equipmentId].DisplayName..(if equipmentId~=value then " only" else "") end
 end
 return readable(value)
end
local formats={one_vs_one="1v1",two_vs_two="2v2",three_vs_three="3v3"}
function Fields.format(id) return formats[id] or readable(id) end
function Fields.formatOrder(formatsById)
 local ids={}
 for id in formatsById do table.insert(ids,id) end
 table.sort(ids,function(a,b)
  local order={one_vs_one=1,two_vs_two=2,three_vs_three=3}
  if order[a] or order[b] then return (order[a] or math.huge)<(order[b] or math.huge) end
  return a<b
 end)
 return ids
end
function Fields.errors(mode,schema)
 local errors={}
 if not mode.name:find("%S") or #mode.name>100 then errors.name="Enter a name of 1–100 characters." end
 if #mode.description>1000 then errors.description="Use at most 1,000 characters." end
 if #mode.instructions>5000 then errors.instructions="Use at most 5,000 characters." end
 if not pcall(Data.asset,mode.thumbnail) then errors.thumbnail="Enter a positive Roblox asset ID using digits only." end
 if #mode.formats==0 then errors.formats="Select at least one team format." end
 if mode.selection.policy=="AssignedWorldsOnly" and #mode.selection.worldIds==0 then errors.selection="Choose at least one assigned world." end
 for id,rule in schema do
  local value=Fields.value(mode,id,rule)
  if rule.kind=="integer" or rule.kind=="decimal" then
   if not Data.finite(value) or value<rule.min or value>rule.max or (rule.kind=="integer" and value%1~=0) then
    errors[id]=string.format("Enter %s from %g to %g.",if rule.kind=="integer" then "a whole number" else "a number",rule.min,rule.max)
   end
  elseif rule.kind=="id" and value~="" and not Data.id(value) then errors[id]="Enter a valid objective requirement ID or leave blank."
  elseif rule.kind=="reference" and not Data.reference(value) then errors[id]="Enter a valid catalog reference." end
 end
 return errors
end
function Fields.serverError(message,schema)
 local token=message:match("Invalid value for ([%w_-]+)") or message:match("Unknown rule: ([%w_-]+)")
  or message:match("permission: ([%w_-]+)")
 if token and schema[token] then return token,"Review the value or override permissions for "..Fields.label(token,schema[token]).."." end
 if message:find("format",1,true) or message:find("participant range",1,true) or message:find("team capacities",1,true) then return "formats","Select a format supported by this rule schema." end
 if message:find("assigned Arena world",1,true) or message:find("Required World",1,true) then
  return "selection","Choose a world that’s still available in the Arena catalog."
 end
 if message:find("objective",1,true) or message:find("goal",1,true) or message:find("prerequisite",1,true) then return "goals",message end
 if message:find("control method",1,true) and schema.manual then return "manual",message end
 if schema.duration and (message:find("time limit",1,true) or message:find("time or score limit",1,true)) then return "duration",message end
 for id,rule in schema do
  message=message:gsub("%f[%w_]"..id:gsub("%-","%%-").."%f[^%w_]",function() return Fields.label(id,rule) end)
 end
 return nil,message
end
return Fields
