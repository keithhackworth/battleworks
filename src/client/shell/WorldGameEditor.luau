-- Contextual controls over the active game record and the existing Arena schema.
local Shared=game.ReplicatedStorage.Shared
local Data=require(Shared.ArenaData)
local Config=require(Shared.WorldGameConfig)
local Objectives=require(Shared.ArenaObjectives)
local Formats=require(Shared.ArenaFormats)
local Editor={}
Editor.__index=Editor
local tabs={"Match","Combat","Racing","Scoring & objectives"}
local scopes={"EachParticipant","EachTeam","TeamA","TeamB","Everyone"}
local simpleParameters={
 ZoneEntryScoring={"points","recipient","enteringTeam","repeatPolicy"},
 ReachCheckpoints={"points","attribution","repetition","direction","completeGoal"},
 ZoneOccupancy={"condition","duration","minimum","points"},
 DestroyTargets={"condition","count","completionPoints"},
}
local markerGoal={ScoringZone="ZoneEntryScoring",OccupancyZone="ZoneOccupancy",RaceCheckpoint="ReachCheckpoints"}
local goalLabels={DestructionPoints="Tank destruction scoring",DestroyTargets="Asset condition"}
local behaviorLabels={ALL="All victory objectives",ANY="Any victory objective",SEQUENTIAL="Victory objectives in order",
 SharedMission="Shared result",ByScope="Result by team or player",TeamA="Team A",TeamB="Team B",
 EachTeam="Each team",EachParticipant="Each participant",Everyone="Everyone",None="None",CannonOnly="Cannons only",GatlingOnly="Gatling only"}
local function sorted(record)
 local keys={}
 for key in record or {} do table.insert(keys,key) end
 table.sort(keys)
 return keys
end
local function find(list,id)
 for index,item in list or {} do if item.id==id then return item,index end end
end

function Editor.new(contexts)
 local owner=contexts.editor
 return setmetatable({contexts=contexts,owner=owner,dialog=owner.view.arenaDialog},Editor)
end

function Editor:active()
 return self.contexts:current()
end

function Editor:mode()
 return Config.makeMode(self:active(),self.contexts.defaults)
end

function Editor:change(change,objects)
 self.contexts:collect()
 local game=Data.copy(self:active())
 if not game then return end
 change(game,Config.editDefinition(game))
 self.contexts:edit(game,objects)
 return game
end

function Editor:caption(value,game)
 if value=="TeamA" then return Config.teamName(game,"alpha") end
 if value=="TeamB" then return Config.teamName(game,"bravo") end
 return behaviorLabels[value] or tostring(value):gsub("(%l)(%u)","%1 %2")
end

function Editor:canBindAsset(entry)
 local item=entry and entry.asset and self.owner.catalog.byPath[entry.asset]
 return item~=nil and item.collider~=nil and not item.zone and not entry.sound
end

function Editor:refresh(entry)
 local view=self.owner.view
 local game=self:active()
 view.gameReadiness.Visible=game~=nil
 view.hint.Visible=game==nil
 view.gameObjectRules.Visible=game~=nil and entry~=nil
  and (self:canBindAsset(entry) or Config.markerCapabilities[entry.kind]~=nil or entry.kind=="RaceStart" or entry.kind=="TeamSpawn" or entry.kind=="TeamSpawnGroup")
 if not game then return end
 local world=self.owner.state.document
 self.readiness=Config.readiness(world,game,self.schema,self.contexts.defaults)
 local count=#self.readiness.missing+#self.readiness.invalid
 view.gameReadiness.Text=if count==0 then  "Ready · Setup" else "Setup · "..count.." to review"
end

function Editor:testInput()
 local envelope=self.contexts:envelope()
 local game=find(envelope.games,self.contexts.active)
 if not game then return nil end
 envelope.games={game}
 return {authoring=envelope,gameId=game.id}
end

function Editor:open(page,selectedId)
 if not self:active() or not self.dialog:hide() then return end
 self.dialog.frame.Visible=true
 self.dialog:clear()
 self.dialog.title.Text=if page=="Selection" then "GAMEPLAY RULES" else "GAME SETTINGS"
 self.dialog.status.Text=""
 if self.schema then self:page(page or "Match",selectedId);return end
 self.dialog:send("ArenaGameAuthoringSchema",{},function(response)
  self.schema=response.schema
  self:refresh(self.owner:selected())
  self:page(page or "Match",selectedId)
 end)
end

local function nextValue(values,current)
 return values[(table.find(values,current) or 0)%#values+1]
end

function Editor:field(label,spec,value,save)
 local dialog=self.dialog
 if value==nil then value=spec.default end
 if spec.kind=="boolean" then dialog:toggle(label,value==true,save)
 elseif spec.kind=="enum" then
  dialog:action(label.." · "..self:caption(value,self:active()),function(control)
   value=nextValue(spec.values,value)
   save(value)
   if control.Parent then control.Text=label.." · "..self:caption(value,self:active()) end
  end)
 elseif spec.kind=="integer" or spec.kind=="decimal" then
  dialog:label(label)
  local field=dialog:input(label,value,function() end)
  field.FocusLost:Connect(function()
   local number=tonumber(field.Text)
   if not Data.finite(number) or number<spec.min or number>spec.max or (spec.kind=="integer" and number%1~=0) then
    dialog.status.Text=label.." needs a number from "..spec.min.." to "..spec.max.."."
    field.Text=tostring(value)
    return
   end
   if number~=value then value=number;save(number) end
   dialog.status.Text=""
  end)
 end
end

function Editor:nameField(label,value,limit,save,optional)
 self.dialog:label(label)
 local field=self.dialog:input(label,value,function() end)
 field.FocusLost:Connect(function()
  local nextName=field.Text:match("^%s*(.-)%s*$")
  if #nextName>limit or (nextName=="" and not optional) or nextName:find("%c") then
   field.Text=value or ""
   self.dialog.status.Text="Enter a valid "..label:lower().."."
   return
  end
  if nextName~=(value or "") then value=nextName;save(if nextName~="" then nextName else nil) end
  self.dialog.status.Text=""
 end)
end

function Editor:writeRule(id,value)
 self:change(function(_,definition) definition.rules[id]=value end)
end

function Editor:rules(page,advanced)
 local mode=self:mode()
 local schema=self.schema.rules
 local common=Config.commonRules[page] or {}
 local included={}
 for _,id in common do
  local spec=schema[id]
  if spec then
   included[id]=true
   self:field(spec.label,spec,mode.rules[id],function(value) self:writeRule(id,value) end)
  end
 end
 if not advanced then
  self.dialog:action("Advanced "..page:lower(),function() self:page(page,nil,true) end)
  return
 end
 if page=="Combat" and advanced==true then
  for _,section in {"Damage policy","Turret & bus","Equipment"} do
   self.dialog:action(section,function() self:page("Combat",nil,section) end)
  end
  return
 end
 for _,id in sorted(schema) do
  local category=if id:sub(1,4)=="race" then "Racing"
   elseif id:find("duration") or id:find("overtime") or id:find("respawn") or id=="manual" or id=="bunny" then "Match" else "Combat"
  local spec=schema[id]
  local subgroup=if id:find("^turret") or id:find("^bus") then "Turret & bus"
   elseif id=="equipment" then "Equipment" else "Damage policy"
  if category==page and not included[id] and id~="raceEnabled" and (page~="Combat" or subgroup==advanced) then
   local label=spec.label:gsub("%(Team A%)",function() return "("..Config.teamName(self:active(),"alpha")..")" end)
    :gsub("%(Team B%)",function() return "("..Config.teamName(self:active(),"bravo")..")" end)
   if id:find("ObjectiveGroup",1,true) then
    local values={""}
    for _,requirement in mode.objectiveRequirements or {} do
     if requirement.capability=="Destructible" then table.insert(values,requirement.id) end
    end
    local current=mode.rules[id] or ""
    local function title()
     local target=find(mode.objectiveRequirements,current)
     return label:gsub("objective requirement ID","target group").." · "..(target and target.name or "Any bound target")
    end
    self.dialog:action(title(),function(control)
     current=nextValue(values,current)
     self:writeRule(id,current)
     control.Text=title()
    end)
   elseif id~="raceRoute" and id~="raceFinish" and id~="raceFailureZone" then
    self:field(label,spec,mode.rules[id],function(value) self:writeRule(id,value) end)
   end
  end
 end
end

function Editor:format()
 local dialog=self.dialog
 local mode=self:mode()
 local first=mode.formats[1]
 local individual=type(first)=="table" and #first.teamSizes==0
 local function use(format)
  self:change(function(_,definition) definition.formats={format} end)
  self:page("Match")
 end
 dialog:action("Players · "..Formats.label(Formats.id(first)),function()
  dialog:clear()
  dialog.title.Text="PLAYER FORMAT"
  for _,id in {"one_vs_one","two_vs_two","three_vs_three"} do dialog:action(Formats.label(id),function() use(id) end) end
  local shape=Formats.resolve(first,self.schema)
  local alpha,bravo=shape.teams.alpha or 1,shape.teams.bravo or 1
  local maximum=shape.maxPlayers or 2
  self:field("Team A capacity",{kind="integer",min=1,max=self.schema.formatLimits.perTeam},alpha,function(n) alpha=n end)
  self:field("Team B capacity",{kind="integer",min=1,max=self.schema.formatLimits.perTeam},bravo,function(n) bravo=n end)
  dialog:action("Use custom teams",function() use({teamSizes={alpha,bravo}}) end)
  self:field("Maximum individual racers",{kind="integer",min=1,max=self.schema.formatLimits.individual},maximum,function(n) maximum=n end)
  dialog:action("Use individual racing",function() use({teamSizes={},minPlayers=1,maxPlayers=maximum}) end)
  dialog:action("Back",function() self:page("Match") end)
 end)
 if not individual then
  for _,team in {"alpha","bravo"} do
   self:nameField(if team=="alpha" then "Team A name" else "Team B name",Config.teamName(self:active(),team),40,function(value)
    self:change(function(game) game.teamNames=game.teamNames or {};game.teamNames[team]=value end)
   end,true)
  end
 end
end

function Editor:publication()
 local dialog=self.dialog
 local library=self.owner.library
 local game=self:active()
 local world=self.contexts:global()
 if not game or not library then return end
 local gameId,worldId=game.id,world.id
 if not library:isAutosaved(worldId) then
  dialog.status.Text="Save this world in My Worlds before publishing."
  return
 end
 local epoch=dialog.epoch
 dialog.status.Text="Saving the revisions to publish…"
 library:flush(function(ok,revision)
  if dialog.epoch~=epoch or not dialog.frame.Visible or not self:active() or self:active().id~=gameId or self.contexts:global().id~=worldId then return end
  local sidecar=library.authoringSaved[worldId]
  if not ok or not sidecar then
   dialog.status.Text=if ok then "Save the game configuration before publishing." else tostring(revision)
   return
  end
  local request={worldId=worldId,worldRevision=revision,gameRevision=sidecar.revision,gameId=gameId}
  dialog:send("ArenaGamePublication",request,function(result)
   dialog:clear()
   dialog.title.Text="PUBLISH "..game.name
   local current=result.publication
   if current then
    local summary=current.summary
    dialog:label("Published from Global revision "..summary.worldRevision.." and games revision "..summary.gameRevision..".")
   end
   dialog:label("Publish Global revision "..revision.." and games revision "..sidecar.revision..".")
   dialog:action(if current then "Publish new version" else "Publish game",function()
    request.publicationRevision=current and current.revision or 0
    dialog:send("ArenaPublishGame",request,function(reply)
     self:page("Readiness")
     dialog.status.Text="Published · Version "..reply.publication.revision
    end)
   end)
   dialog:action("Back",function() self:page("Readiness") end)
  end)
 end)
end

function Editor:page(page,selectedId,advanced)
 local dialog=self.dialog
 local game=self:active()
 if not game then return end
 self.contexts:collect()
 game=self:active()
 dialog:clear();dialog.status.Text=""
 dialog.title.Text=game.name.." / "..page:upper()
 if page=="Selection" then self:selection(selectedId);return end
 if page=="Readiness" then
  self:refresh(self.owner:selected())
  for _,item in self.readiness.invalid do dialog:label("Review · "..item) end
  for _,item in self.readiness.missing do dialog:label(item) end
  if self.readiness.ready then dialog:label("Ready for a competitive test. The server checks deployment and course geometry at launch.") end
  dialog:action("Game Settings",function() self:page("Match") end)
  dialog:action("Publish game",function() self:publication() end)
  return
 end
 dialog:action("Setup checklist",function() self:page("Readiness") end)
 for _,section in tabs do
  if section~=page then dialog:action(section,function() self:page(section) end) end
 end
 if page=="Match" then self:format();self:rules(page,advanced)
 elseif page=="Combat" then self:rules(page,advanced)
 elseif page=="Racing" then
  local rules=self:mode().rules
  dialog:toggle("Racing",rules.raceEnabled==true,function(value)
   self:change(function(draft) Config.enableRace(draft,value) end)
   self:page("Racing")
  end)
  if rules.raceEnabled then
   for _,id in {rules.raceRoute,rules.raceFinish} do
    local target=find(game.definition.objectiveRequirements,id)
    if target then dialog:action(target.name,function() self:targets(id,function() self:page("Racing") end) end) end
   end
   if rules.raceFailureZone and rules.raceFailureZone~="" then
    dialog:action("Failure zone",function() self:targets(rules.raceFailureZone,function() self:page("Racing") end) end)
    dialog:action("Remove failure zone rule",function()
     self:writeRule("raceFailureZone","");self:page("Racing")
    end)
   else dialog:action("Add failure zone rule",function()
    self:change(function(draft,definition)
     Config.requirement(draft,"race_failure","Race failure zone","ScoringZone","Many")
     definition.rules.raceFailureZone="race_failure"
    end)
    self:page("Racing")
   end) end
   self:rules(page,advanced)
  end
 else self:goals() end
end

local function destructionGoal()
 return {id="tank_destruction",kind="DestructionPoints",name="Tank destruction scoring",description="",
  scope="EachTeam",parameters={},endsMatch=false,objectives={}}
end

function Editor:goals()
 local dialog=self.dialog
 local mode=self:mode()
 dialog:label("Objectives and scoring")
 local scoring=mode.goals==nil and self.schema.defaultDestructionScoring
 for _,goal in mode.goals or {} do if goal.kind=="DestructionPoints" then scoring=true;break end end
 dialog:toggle("Tank destruction scoring",scoring==true,function(on)
  self:change(function(_,definition)
   definition.goals=definition.goals or {}
   if on then table.insert(definition.goals,1,destructionGoal())
   else
    for index=#definition.goals,1,-1 do
     if definition.goals[index].kind=="DestructionPoints" then
      local removed=table.remove(definition.goals,index)
      for _,goal in definition.goals do
       local at=table.find(goal.dependsOn or {},removed.id)
       if at then table.remove(goal.dependsOn,at) end
      end
     end
    end
   end
  end)
 end)
 for _,goal in mode.goals or {} do if goal.kind~="DestructionPoints" then dialog:action(goal.name,function() self:goal(goal.id) end) end end
 dialog:action("Add objective",function() self:goalPicker() end)
 dialog:action("Victory conditions",function()
  dialog:clear();dialog.title.Text="VICTORY CONDITIONS"
  self:field("Complete",{kind="enum",values={"ALL","ANY","SEQUENTIAL"},default="ALL"},mode.goalComposition,function(value)
   self:change(function(_,definition) definition.goalComposition=value end)
  end)
  self:field("Outcome",{kind="enum",values={"ByScope","SharedMission"},default="ByScope"},mode.goalOutcome,function(value)
   self:change(function(_,definition) definition.goalOutcome=value end)
  end)
  if mode.rules.raceEnabled then
   dialog:label("Race Settings controls finish order. Add a Reach a score objective if points can end the race.")
  else self:field("Score limit",self.schema.rules.scoreLimit,mode.rules.scoreLimit,function(value)self:writeRule("scoreLimit",value)end) end
  dialog:action("Back",function() self:page("Scoring & objectives") end)
 end)
end

function Editor:goalPicker(selected)
 local dialog=self.dialog
 dialog:clear();dialog.title.Text="ADD OBJECTIVE"
 local kind=selected and selected.kind
 local capability=kind and Config.markerCapabilities[kind] or (selected and "Destructible")
 for _,id in sorted(self.schema.goalHandlers) do
  local spec=self.schema.goalHandlers[id]
  if id~="DestructionPoints" and (not selected or (spec.objectives and table.find(spec.objectives.capabilities,capability))) then
   dialog:action(goalLabels[id] or spec.name,function() self:createGoal(id,selected) end)
  end
 end
 dialog:action("Back",function() self:page(if selected then "Selection" else "Scoring & objectives",selected and selected.id) end)
end

local function promote(object)
 object.destructible=true
 if not object.solid or (object.durability and object.durability.objective==false) then
  object.durability=object.durability or {}
  object.durability.objective=true
 end
end

function Editor:setTargets(requirement,targets)
 self:change(function(draft)
  draft.bindings=draft.bindings or {}
  draft.bindings[requirement.id]=Data.copy(targets)
 end,if requirement.capability=="Destructible" then function(document)
  for _,object in document.objects do if table.find(targets,object.id) then promote(object) end end
 end else nil)
end

function Editor:createGoal(kind,selected)
 local spec=self.schema.goalHandlers[kind]
 local existing=self:active().definition or {}
 if #(existing.goals or {})>=64 or (spec.objectives and #(existing.objectiveRequirements or {})>=32) then
  self.dialog.status.Text="This game has reached its objective or target group limit."
  return
 end
 local id=self.contexts:nextId("goal_")
 local scope=spec.defaultScope or "EachTeam"
 local format=self:mode().formats[1]
 if type(format)=="table" and #format.teamSizes==0 and scope~="Everyone" then scope="EachParticipant" end
 self:change(function(game,definition)
  if not definition.goals then
   definition.goals=if self.schema.defaultDestructionScoring then {destructionGoal()} else {}
  end
  local goal={id=id,kind=kind,name=goalLabels[kind] or spec.name,description="",scope=scope,parameters={},endsMatch=false,objectives={}}
  if kind=="ZoneEntryScoring" then goal.parameters.recipient="Individual" end
  if spec.objectives and spec.objectives.min>0 then
   local capability=if selected then (Config.markerCapabilities[selected.kind] or "Destructible") else spec.objectives.capabilities[1]
   local requirement=Config.requirement(game,id.."_t",goal.name,capability,if capability=="Checkpoint" then "Route" elseif capability=="Finish" then "One" else "Many")
   table.insert(goal.objectives,requirement.id)
   if selected then game.bindings=game.bindings or {};game.bindings[requirement.id]={selected.id} end
  end
  table.insert(definition.goals,goal)
 end,if selected and self:canBindAsset(selected) then function(document)
  for _,object in document.objects do if object.id==selected.id then promote(object) end end
 end else nil)
 self:goal(id)
end

function Editor:goal(id,advanced)
 local game=self:active()
 local definition=game.definition
 local goal,index=find(definition.goals,id)
 if not goal then self:page("Scoring & objectives");return end
 local dialog=self.dialog
 local spec=self.schema.goalHandlers[goal.kind]
 dialog:clear();dialog.title.Text=goal.name
 local function edit(key,value)
  self:change(function(_,draft) find(draft.goals,id)[key]=value end)
 end
 self:nameField("Objective name",goal.name,100,function(value) edit("name",value) end)
 if goal.kind~="DestructionPoints" then
  self:field("Applies to",{kind="enum",values=if goal.kind=="ReachCheckpoints" then {"EachParticipant","EachTeam","TeamA","TeamB"} else scopes},goal.scope,function(value) edit("scope",value) end)
  dialog:toggle("Can finish the match",goal.endsMatch,function(value)
   self:change(function(_,draft)
    local current=find(draft.goals,id)
    current.endsMatch=value
    if not value then current.finishOutcome=nil end
    if value and (current.kind=="ReachCheckpoints" or current.kind=="ZoneEntryScoring") then current.parameters.completeGoal=true end
   end)
   self:goal(id,advanced)
  end)
  if goal.endsMatch then
   self:field("On completion",{kind="enum",values={"Victory","Defeat"},default="Victory"},goal.finishOutcome,function(value) edit("finishOutcome",value) end)
  end
 end
 local keys=if advanced or not simpleParameters[goal.kind] then sorted(spec.parameters) else simpleParameters[goal.kind]
 for _,key in keys do
  local field=spec.parameters[key]
  if field then self:field(field.label,field,goal.parameters[key],function(value)
   self:change(function(_,draft) find(draft.goals,id).parameters[key]=value end)
  end) end
 end
 for _,targetId in goal.objectives or {} do
  local target=find(definition.objectiveRequirements,targetId)
  if target then dialog:action("Targets · "..target.name,function() self:targets(targetId,function() self:goal(id,advanced) end) end) end
 end
 if spec.objectives and #(goal.objectives or {})<spec.objectives.max then
  dialog:action("Add target group",function()
   self:targetKinds(id,spec.objectives.capabilities)
  end)
 end
 if advanced then
  for n=1,index-1 do
   local prerequisite=definition.goals[n]
   dialog:toggle("After "..prerequisite.name,table.find(goal.dependsOn or {},prerequisite.id)~=nil,function(on)
    self:change(function(_,draft)
     local current=find(draft.goals,id)
     current.dependsOn=current.dependsOn or {}
     local at=table.find(current.dependsOn,prerequisite.id)
     if on and not at then table.insert(current.dependsOn,prerequisite.id) elseif at then table.remove(current.dependsOn,at) end
    end)
   end)
  end
  if index>1 then dialog:action("Move earlier",function()
   self:moveGoal(id,-1);self:goal(id,true)
  end) end
  if index<#definition.goals then dialog:action("Move later",function()
   self:moveGoal(id,1);self:goal(id,true)
  end) end
 else dialog:action("Advanced objective settings",function() self:goal(id,true) end) end
 dialog:action("Remove objective",function()
  self:change(function(_,draft)
   local _,at=find(draft.goals,id)
   table.remove(draft.goals,at)
   for _,other in draft.goals do
    local n=table.find(other.dependsOn or {},id)
    if n then table.remove(other.dependsOn,n) end
   end
  end)
  self:page("Scoring & objectives")
 end)
 dialog:action("Back to objectives",function() self:page("Scoring & objectives") end)
end

function Editor:moveGoal(id,offset)
 self:change(function(_,draft)
  local _,index=find(draft.goals,id)
  draft.goals[index],draft.goals[index+offset]=draft.goals[index+offset],draft.goals[index]
 end)
end

function Editor:targetKinds(goalId,capabilities)
 local dialog=self.dialog
 if #(self:active().definition.objectiveRequirements or {})>=32 then dialog.status.Text="This game already has 32 target groups.";return end
 dialog:clear();dialog.title.Text="TARGET TYPE"
 for _,capability in capabilities do
  dialog:action(Objectives.capabilities[capability],function()
   local id=self.contexts:nextId("target_")
   self:change(function(game,definition)
    local goal=find(definition.goals,goalId)
    Config.requirement(game,id,goal.name.." · "..Objectives.capabilities[capability],capability,
     if capability=="Checkpoint" then "Route" elseif capability=="Finish" then "One" else "Many")
    goal.objectives=goal.objectives or {}
    table.insert(goal.objectives,id)
   end)
   self:targets(id,function() self:goal(goalId) end)
  end)
 end
 dialog:action("Back",function() self:goal(goalId) end)
end

function Editor:targets(id,back)
 local dialog=self.dialog
 local game=self:active()
 local requirement=find(game.definition.objectiveRequirements,id)
 local chosen=Data.copy((game.bindings or {})[id] or {})
 local ordered=requirement.cardinality=="Route" or requirement.cardinality=="Ordered"
 local entries={}
 for _,object in self.owner.state.document.objects do
  if requirement.capability=="Destructible" and self:canBindAsset(object) then
   local item=self.owner.catalog.byPath[object.asset]
   table.insert(entries,{id=object.id,name=object.name or item.name or "Asset",position=object.position,promote=Objectives.destructibleIssue(object)~=nil})
  end
 end
 for _,marker in (self.owner.state.document.gameplay or {}).markers or {} do
  if Config.markerCapabilities[marker.kind]==requirement.capability then
   table.insert(entries,{id=marker.id,name=marker.name or Objectives.capabilities[requirement.capability],sequence=marker.properties.sequence,position=marker.position})
  end
 end
 table.sort(entries,function(a,b)
  if ordered and (a.sequence or 0)~=(b.sequence or 0) then return (a.sequence or 0)<(b.sequence or 0) end
  return a.name<b.name or (a.name==b.name and a.id<b.id)
 end)
 local counts={}
 for _,entry in entries do counts[entry.name]=(counts[entry.name] or 0)+1 end
 local byId={}
 for _,entry in entries do
  byId[entry.id]=entry
  if counts[entry.name]>1 then entry.name..=string.format(" · %.0f, %.0f",entry.position[1],entry.position[3]) end
 end
 local query=""
 local function render()
  dialog:clear();dialog.title.Text=requirement.name.." / TARGETS"
  dialog:label(if ordered then "Pick checkpoints in traversal order. Selected checkpoints can be reordered." else "Select the assets or markers used by this rule.")
  local rows={}
  local filter=dialog:input("Search targets",query,function(text)
   query=text
   for _,row in rows do row.control.Visible=row.name:lower():find(query:lower(),1,true)~=nil end
  end)
  if #entries==0 then dialog:label("No matching objects on this map yet. You can save the game and add them later.") end
  local function toggle(entry)
   local at=table.find(chosen,entry.id)
   if at then table.remove(chosen,at)
   elseif requirement.cardinality=="One" then chosen={entry.id}
   elseif #chosen<512 then table.insert(chosen,entry.id) end
   render()
  end
  if requirement.cardinality~="One" then
   dialog:action("Select all matching",function()
    for _,entry in entries do
     if #chosen<512 and entry.name:lower():find(query:lower(),1,true) and not table.find(chosen,entry.id) then table.insert(chosen,entry.id) end
    end
    render()
   end)
  end
  for _,entry in entries do
   local at=table.find(chosen,entry.id)
   local caption=(if at then (if ordered then tostring(at).." · " else "✓ ") else "")..entry.name
   if entry.promote then caption..=" · Enables destructibility" end
   local control=dialog:action(caption,function() toggle(entry) end)
   control.Visible=entry.name:lower():find(filter.Text:lower(),1,true)~=nil
   table.insert(rows,{name=entry.name,control=control})
  end
  for index,target in chosen do
   if not byId[target] then
    dialog:action("Remove missing target",function() table.remove(chosen,index);render() end)
   elseif ordered and index>1 then
    dialog:action("Move "..byId[target].name.." earlier",function()
     chosen[index],chosen[index-1]=chosen[index-1],chosen[index];render()
    end)
   end
  end
  dialog:action("Apply targets",function()
   self:setTargets(requirement,chosen)
   back()
  end)
  dialog:action("Cancel",back)
 end
 render()
end

function Editor:selection(id)
 local entry=self.owner.state:find(id)
 if not entry then return end
 local dialog=self.dialog
 local game=self:active()
 local definition=game.definition or {}
 dialog:label(entry.name or (entry.kind and (Config.markerCapabilities[entry.kind] or "Race start")) or "Selected asset")
 local associated=false
 for _,goal in definition.goals or {} do
  for _,requirement in goal.objectives or {} do
   if table.find((game.bindings or {})[requirement] or {},id) then
    dialog:action(goal.name,function() self:goal(goal.id) end)
    associated=true;break
   end
  end
 end
 if not associated then dialog:label("No objective uses this object yet.") end
 local capability=Config.markerCapabilities[entry.kind] or (self:canBindAsset(entry) and "Destructible")
 local compatible={}
 for _,requirement in definition.objectiveRequirements or {} do
  if requirement.capability==capability and not table.find((game.bindings or {})[requirement.id] or {},id) then
   table.insert(compatible,requirement)
  end
 end
 if #compatible>0 then
  dialog:action("Use in an existing rule",function()
   dialog:clear();dialog.title.Text="BIND SELECTED OBJECT"
   for _,requirement in compatible do
    local caption=requirement.name
    if requirement.capability=="Destructible" and Objectives.destructibleIssue(entry) then caption..=" · Enables destructibility" end
    dialog:action(caption,function()
     local targets=Data.copy((self:active().bindings or {})[requirement.id] or {})
     if requirement.cardinality=="One" then targets={id} else table.insert(targets,id) end
     self:setTargets(requirement,targets)
     self:page("Selection",id)
    end)
   end
   dialog:action("Cancel",function() self:page("Selection",id) end)
  end)
 end
 if entry.kind=="TeamSpawn" or entry.kind=="TeamSpawnGroup" or entry.kind=="RaceStart" then
  local values=if entry.kind=="RaceStart" then {"alpha","bravo","Individual"} else {"alpha","bravo"}
  local current=entry.team or "Individual"
  local function label()
   return "Starting team · "..(if current=="Individual" then "Individual" else Config.teamName(self:active(),current))
  end
  dialog:action(label(),function(control)
   current=nextValue(values,current)
   self:change(function() end,function(document)
    for _,marker in document.gameplay.markers or {} do
     if marker.id==id then marker.team=if current=="Individual" then nil else current end
    end
   end)
   control.Text=label()
  end)
 end
 local suggested=markerGoal[entry.kind] or (self:canBindAsset(entry) and "DestroyTargets")
 if suggested then
  dialog:action("Add "..(goalLabels[suggested] or self.schema.goalHandlers[suggested].name),function()
   self:createGoal(suggested,entry)
  end)
  dialog:action("More objective types",function() self:goalPicker(entry) end)
 end
 if entry.kind=="RaceCheckpoint" or entry.kind=="RaceFinish" or entry.kind=="RaceStart" then
  dialog:action("Race settings",function() self:page("Racing") end)
  local rules=definition.rules or {}
  local target=if entry.kind=="RaceCheckpoint" then rules.raceRoute elseif entry.kind=="RaceFinish" then rules.raceFinish else nil
  if target and rules.raceEnabled then
   dialog:action("Use in the race",function()
    self:change(function(draft)
     draft.bindings=draft.bindings or {}
     local values=draft.bindings[target] or {}
     if entry.kind=="RaceFinish" then values={id} elseif not table.find(values,id) then table.insert(values,id) end
     draft.bindings[target]=values
    end)
    self:page("Racing")
   end)
  end
 end
 if entry.kind=="ScoringZone" and definition.rules and definition.rules.raceEnabled and not (definition.rules.raceFailureZone and definition.rules.raceFailureZone~="") then
  dialog:action("Use as race failure zone",function()
   self:change(function(draft,rules)
    Config.requirement(draft,"race_failure","Race failure zone","ScoringZone","Many")
    rules.rules.raceFailureZone="race_failure"
    draft.bindings=draft.bindings or {};draft.bindings.race_failure={id}
   end)
   self:page("Racing")
  end)
 end
 dialog:action("Game Settings",function() self:page("Match") end)
end

return Editor
