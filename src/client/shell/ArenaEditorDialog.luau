local Objectives=require(game.ReplicatedStorage.Shared.ArenaObjectives)
local Formats=require(game.ReplicatedStorage.Shared.ArenaFormats)
local ModeFields=require(script.Parent.ArenaModeFields)
local ModeWorkspace=require(script.Parent.ArenaModeWorkspace)
local Skin=require(script.Parent.WorldEditorSkin)
local MatchView=require(script.Parent.ArenaMatchView)
local Data=require(game.ReplicatedStorage.Shared.ArenaData)
local Dialog={}
Dialog.__index=Dialog

local captions={one_vs_one="1v1",two_vs_two="2v2",three_vs_three="3v3",
 AnyCompatibleWorld="Any Compatible World",AssignedWorldsOnly="Assigned Worlds Only",RequiredWorld="Required World"}
local function caption(id) return captions[id] or Formats.label(id):gsub("_"," ") end
local function keys(record)
 local result={}
 for id in record do table.insert(result,id) end
 table.sort(result)
 return result
end
local function make(class,parent,props)
 local node=Instance.new(class)
 for key,value in props do node[key]=value end
 node.Parent=parent
 return node
end
local function button(parent,label)
 return make("TextButton",parent,{Text=label,Font=Skin.font,TextSize=14,TextColor3=Skin.ink,BackgroundColor3=Skin.recess,
  Size=UDim2.new(1,-8,0,30),BorderSizePixel=0,Selectable=true})
end

function Dialog.new(parent,request)
 local self=setmetatable({request=request,epoch=0,parent=parent},Dialog)
 self.frame=make("Frame",parent,{Name="ArenaEditorModal",Visible=false,Active=true,Size=UDim2.fromScale(1,1),
  BackgroundColor3=Skin.recess,BackgroundTransparency=.25,ZIndex=24})
 local panel=Skin.inset(self.frame,"ArenaEditorPanel")
 self.panel=panel
 panel.AnchorPoint=Vector2.new(.5,.5);panel.Position=UDim2.fromScale(.5,.5);panel.Size=UDim2.fromScale(.94,.94)
 self.panelLimit=make("UISizeConstraint",panel,{MaxSize=Vector2.new(700,730)})
 local header,title=Skin.header(panel,"ARENA")
 self.header=header
 self.title=title
 header.Position=UDim2.fromOffset(8,5);header.Size=UDim2.new(1,-16,0,27)
 self.list=make("ScrollingFrame",panel,{Position=UDim2.fromOffset(8,37),Size=UDim2.new(1,-16,1,-113),
  AutomaticCanvasSize=Enum.AutomaticSize.Y,CanvasSize=UDim2.fromOffset(0,0),ScrollBarThickness=5,
  BackgroundTransparency=1,ScrollingDirection=Enum.ScrollingDirection.Y})
 make("UIListLayout",self.list,{Padding=UDim.new(0,4),SortOrder=Enum.SortOrder.LayoutOrder})
 self.status=make("TextLabel",panel,{Text="",TextWrapped=true,TextColor3=Skin.ink,TextSize=13,Font=Skin.font,BackgroundTransparency=1,
  Position=UDim2.new(0,8,1,-75),Size=UDim2.new(1,-16,0,39)})
 local close=button(panel,"Close")
 close.Position=UDim2.new(1,-96,1,-33);close.Size=UDim2.fromOffset(88,28)
 self.close=close
 close.Activated:Connect(function() self:hide() end)
 return self
end

function Dialog:releaseWorkspace()
 if not self.modeWorkspace then return end
 self.modeWorkspace:destroy()
 self.modeWorkspace=nil
 self.header.Visible=true;self.list.Visible=true;self.status.Visible=true;self.close.Visible=true
 self.panelLimit.MaxSize=Vector2.new(700,730)
end

function Dialog:hide(force)
 if self.modeWorkspace and not force and (self.busy or self.modeWorkspace:dirty()) then
  self.modeWorkspace:confirm(function() self:hide(true) end)
  return false
 end
 self:releaseWorkspace()
 self:clearTargetFooter()
 self.epoch+=1
 self.frame.Visible=false
 self.busy=false
 if self.testing then
  local id=self.testing
  self.testing=nil
  task.spawn(function() pcall(self.request,"ArenaTestReturn",{matchId=id}) end)
 end
 if self.hud then
  self.frame.Parent=self.parent
  self.frame.Size=UDim2.fromScale(1,1);self.frame.Position=UDim2.fromScale(0,0)
  self.hud:Destroy();self.hud=nil
 end
 return true
end

function Dialog:send(action,payload,onSuccess,onStale,onError)
 if self.busy then return end
 self.busy=true
 self.status.Text="Working…"
 local epoch=self.epoch
 task.spawn(function()
  local ok,result=pcall(self.request,action,payload)
  if epoch~=self.epoch then
   if onStale and ok and type(result)=="table" and result.ok then onStale(result) end
   return
  end
  self.busy=false
  if not ok or type(result)~="table" or not result.ok then
   local message=if ok and type(result)=="table" then result.message or "Arena service unavailable" else "Arena service unavailable"
   self.status.Text=message
   if onError then onError(message) end
   return
  end
  self.status.Text=""
  onSuccess(result)
 end)
end

function Dialog:clearTargetFooter()
 if not self.targetFooter then return end
 Skin.release(self.targetSkin)
 self.targetFooter:Destroy()
 self.targetSkin=nil;self.targetFooter=nil
 self.close.Visible=true
end

function Dialog:clear(keepScroll)
 self:clearTargetFooter()
 for _,child in self.list:GetChildren() do if child:IsA("GuiObject") then child:Destroy() end end
 if not keepScroll then self.list.CanvasPosition=Vector2.zero end
 self.order=0
end

function Dialog:add(node)
 self.order+=1
 node.LayoutOrder=self.order
 return node
end

function Dialog:label(text)
 return self:add(make("TextLabel",self.list,{Text=text,TextWrapped=true,TextXAlignment=Enum.TextXAlignment.Left,
  BackgroundTransparency=1,Font=Skin.font,TextColor3=Skin.ink,TextSize=14,Size=UDim2.new(1,-10,0,24),AutomaticSize=Enum.AutomaticSize.Y}))
end

function Dialog:action(text,callback)
 local control=self:add(button(self.list,text))
 control.Activated:Connect(function() if not self.busy then callback(control) end end)
 return control
end

function Dialog:input(label,value,changed)
 self:label(label)
 local field=self:add(make("TextBox",self.list,{Text=tostring(value or ""),PlaceholderText=label,ClearTextOnFocus=false,
  TextColor3=Skin.ink,BackgroundColor3=Skin.recess,BorderSizePixel=0,Font=Skin.font,TextSize=14,Size=UDim2.new(1,-8,0,32)}))
 field:GetPropertyChangedSignal("Text"):Connect(function() changed(field.Text) end)
 return field
end

function Dialog:toggle(label,value,changed)
 local function text() return (if value then "ON  /  " else "OFF  /  ")..label end
 return self:action(text(),function(control)
  value=not value
  changed(value)
  control.Text=text()
 end)
end

function Dialog:rule(id,rule,value,values)
 local label=rule.label or caption(id)
 if rule.kind=="boolean" then
  self:toggle(label,value,function(nextValue) values[id]=nextValue end)
 elseif rule.kind=="enum" then
  self:action(label..": "..value,function(control)
   value=rule.values[(table.find(rule.values,value) or 0)%#rule.values+1]
   values[id]=value
   control.Text=label..": "..value
  end)
 elseif rule.kind=="integer" or rule.kind=="decimal" then
  self:input(string.format("%s (%g–%g)",label,rule.min,rule.max),value,function(text) values[id]=tonumber(text) or text end)
 else
  self:input(label.." ("..tostring(rule.reference)..")",value,function(text) values[id]=text end)
 end
end

local function toggleList(values,id,on)
 local index=table.find(values,id)
 if on and not index then table.insert(values,id) elseif not on and index then table.remove(values,index) end
end
local function optional(value) return value~="" and value or nil end
local function shown(value,default) if value==nil then return default end return value end

function Dialog:showWorld(info,keepScroll)
 self:clear(keepScroll)
 local metadata=info.metadata
 local draft={enabled=metadata.enabled,formats=Data.copy(metadata.formats),description=metadata.description,
  thumbnail=metadata.thumbnail,modeRules=Data.copy(metadata.modeRules),objectiveBindings=Data.copy(metadata.objectiveBindings or {})}
 self:label("Private compatibility: "..(if info.privateReady then "Ready for private matches when available" else "Requirements not met"))
 self:label("Official catalog: "..(if info.changed then "Published with unpublished draft changes" elseif info.publication and info.publication.active then "Published"
  elseif info.publicReady then "Ready for official publication" else "Requirements not met"))
 self:toggle("Arena eligibility",draft.enabled,function(value) draft.enabled=value end)
 self:label("SUPPORTED COMPETITION FORMATS")
 for _,format in info.formats do self:toggle(caption(format),table.find(draft.formats,format)~=nil,function(on) toggleList(draft.formats,format,on) end) end
 self:input("Arena description",draft.description,function(value) draft.description=value end)
 self:input("Roblox thumbnail asset ID",draft.thumbnail,function(value) draft.thumbnail=optional(value) end)
 for _,entry in info.modes do
  self:label(entry.name..(if entry.draft then " (unpublished draft)" else "").." / "..(if entry.assigned and entry.policy=="RequiredWorld" then "Required world"
   elseif entry.assigned then "Explicitly assigned" else caption(entry.policy)))
  for _,id in keys(entry.formats) do
   local format=entry.formats[id]
   self:label(caption(id).." / "..format.status..(if format.compatible and not format.playable then " • Authoring only" else ""))
   for _,issue in format.issues do
    local marker=issue:match("^([%w_-]+) / position") or issue:match("^([%w_-]+): use a team") or issue:match("%(([%w_-]+)%)$")
    if marker and self.onLocate then
     self:label(issue)
     self:action("Locate "..marker,function()
      if self.onLocate(marker) then self:hide() else self.status.Text="Marker is unavailable in this draft." end
     end)
    else self:label(issue) end
   end
  end
  if entry.objectives and #entry.objectives>0 then
   self:label("OBJECTIVE BINDINGS")
   local bindings=draft.objectiveBindings[entry.id] or {}
   local function repaint()
    draft.objectiveBindings[entry.id]=bindings
    local nextInfo=table.clone(info)
    nextInfo.metadata=draft
    self:showWorld(nextInfo,true)
   end
   for _,objective in entry.objectives do
    local chosen=bindings[objective.id] or {}
    local names={}
    for _,id in chosen do
     local target=entry.targets[id]
     local name=target and (if objective.cardinality=="Route" then target.checkpointGroup or target.name else target.name)
     table.insert(names,name or "Missing target ("..id..")")
    end
    self:label(objective.name.." / "..Objectives.capabilities[objective.capability].." / "..Objectives.targetLabel(objective))
    self:label(#names>0 and table.concat(names,if objective.cardinality=="Ordered" or objective.cardinality=="Route" then " → " else ", ") or "Unbound")
    self:action("Choose targets for "..objective.name,function() self:objectiveTargets(entry,objective,chosen,function(targets)
     bindings[objective.id]=targets
     repaint()
    end,repaint) end)
    if self.onLocate and #chosen==1 and entry.targets[chosen[1]] then
     self:action("Locate "..names[1],function() if self.onLocate(chosen[1]) then self:hide() end end)
    end
   end
  end
  for _,id in keys(entry.rules) do
   local values=draft.modeRules[entry.id] or {}
   local rule=entry.rules[id]
   local function override()
    draft.modeRules[entry.id]=values
    values[id]=shown(values[id],entry.defaults[id])
    self:showWorld({id=info.id,source=info.source,revision=info.revision,metadata=draft,modes=info.modes,formats=info.formats,
     privateReady=info.privateReady,publicReady=info.publicReady,publication=info.publication,changed=info.changed},true)
   end
   if values[id]==nil then self:action("Override "..caption(id),override) else
    self:rule(id,rule,values[id],values)
    self:action("Reset "..caption(id).." to mode default",function()
     values[id]=nil
     if next(values)==nil then draft.modeRules[entry.id]=nil end
     self:showWorld({id=info.id,source=info.source,revision=info.revision,metadata=draft,modes=info.modes,formats=info.formats,
      privateReady=info.privateReady,publicReady=info.publicReady,publication=info.publication,changed=info.changed},true)
    end)
   end
  end
 end
 self:action("Save Arena configuration",function()
  self:send("ArenaSaveWorld",{id=info.source.id,revision=info.revision,sourceRevision=info.source.revision,sourceIdentity=info.source.identity,metadata=draft},function(response)
   self:showWorld(response.world)
   self.status.Text="Arena configuration saved."
  end)
 end)
end

function Dialog:objectiveTargets(entry,objective,original,confirm,back)
 local targets=Data.copy(original)
 local kind=Objectives.targetKind(objective)
 local function targetName(target)
  return if kind=="Route" and target.checkpointGroup then target.checkpointGroup else target.name
 end
 local query=""
 local function render()
  self:clear(true)
  self:label(objective.name.." / "..Objectives.targetLabel(objective))
  if kind=="Route" then
   local route={}
   for _,id in targets do table.insert(route,entry.targets[id] and targetName(entry.targets[id]) or "Missing checkpoint") end
   self:label(if #route==0 then "Select named checkpoints in the order players must reach them." else table.concat(route," → "))
   if #route>0 then self:action("Clear checkpoint order",function() table.clear(targets);render() end) end
  end
  local search=self:input("Search target names",query,function(value) query=value end)
  local style={on=function(_,signal,callback) return signal:Connect(callback) end}
  self.targetSkin=style
  Skin.field(style,search)
  local rows={}
  local function filter()
   for control,name in rows do control.Visible=name:lower():find(query:lower(),1,true)~=nil end
  end
  if search then search:GetPropertyChangedSignal("Text"):Connect(function() query=search.Text;filter() end) end
  local ids=keys(entry.targets)
  table.sort(ids,function(a,b)
   local left,right=entry.targets[a],entry.targets[b]
   if kind=="Ordered" and left.sequence~=right.sequence then return (left.sequence or 0)<(right.sequence or 0) end
   if left.name==right.name then return a<b end
   return left.name<right.name
  end)
  local represented={}
  if kind=="Route" then
   for _,id in targets do
    local target=entry.targets[id]
    if target and target.checkpointGroup then represented[target.checkpointGroup]=id end
   end
  end
  for _,id in ids do
   local target=entry.targets[id]
   if target.capability~=objective.capability then continue end
   local group=if kind=="Route" then target.checkpointGroup else nil
   if group then
    if represented[group] and represented[group]~=id then continue end
    represented[group]=id
   end
   local title=if target.sequence and kind~="Route" then tostring(target.sequence)..". "..target.name else targetName(target)
   local control=self:action((if table.find(targets,id) then "Selected  •  " else "")..title,function()
    local index=table.find(targets,id)
    if index then table.remove(targets,index)
    elseif kind=="One" then targets={id}
    else
     table.insert(targets,id)
     if kind=="Ordered" then
      local positions={}
      for order,targetId in ids do positions[targetId]=order end
      table.sort(targets,function(a,b) return (positions[a] or math.huge)<(positions[b] or math.huge) end)
     end
    end
    render()
   end)
   Skin.button(style,control,{size=13})
   Skin.select(control,table.find(targets,id)~=nil)
   rows[control]=title.." "..target.name
  end
  if not next(rows) then self:label("No compatible targets. Name the assets in the inspector and enable Destructible for destroy targets.") end
  if kind=="Group" then
   local groups={}
   for _,id in ids do
    local target=entry.targets[id]
    if target.capability==objective.capability and target.group then
     groups[target.group]=groups[target.group] or {}
     table.insert(groups[target.group],id)
    end
   end
   for _,group in keys(groups) do
    local members=groups[group]
    local action=self:action("Select group • "..group.." ("..#members..")",function() targets=Data.copy(members);render() end)
    Skin.button(style,action,{size=13})
    rows[action]=group
   end
  end
  if kind=="One" then
   self:action("Match by Name",function()
    local matches={}
    for id,target in entry.targets do
     if target.capability==objective.capability and target.name:lower()==objective.name:lower() then table.insert(matches,id) end
    end
    if #matches~=1 then self.status.Text="No unique compatible target has that name.";return end
    targets=matches;render()
   end)
  end
  self.close.Visible=false
  local footer=make("Frame",self.panel,{Name="ObjectiveTargetActions",BackgroundTransparency=1,
   Position=UDim2.new(0,8,1,-33),Size=UDim2.new(1,-16,0,28)})
  self.targetFooter=footer
  local cancel=button(footer,"Cancel")
  cancel.Size=UDim2.fromOffset(90,28)
  Skin.button(style,cancel,{size=13})
  cancel.Activated:Connect(back)
  local apply=button(footer,"Use Selected Targets")
  apply.Size=UDim2.fromOffset(164,28);apply.Position=UDim2.new(1,-164,0,0)
  Skin.button(style,apply,{size=13,gold=true})
  apply.Activated:Connect(function() confirm(targets) end)
  filter()
 end
 render()
end

function Dialog:openWorld(id,dirty)
 if not self:hide() then return end
 self:clear();self.status.Text=""
 self.frame.Visible=true;self.title.Text="WORLD SETTINGS  /  ARENA CONFIGURATION"
 if dirty then self:label("Save current world edits before changing Arena configuration.") return end
 self:send("ArenaWorld",{id=id},function(response) self:showWorld(response.world) end)
end

function Dialog:showGames(data)
 self:clear()
 self:label("GAME MODE MANAGER")
 for _,draft in data.drafts do
  local pointer=data.publications[draft.value.id]
  local status=if draft.value.archived then "Archived" elseif pointer and pointer.active then
   (if pointer.draftRevision==draft.revision then "Published" else "Published • unpublished draft") else "Draft"
  self:action(draft.value.name.." / "..status,function() self:editMode(data,Data.copy(draft.value),draft.revision) end)
 end
 for _,definition in data.implementations do
  self:action("New "..ModeFields.label(definition.key).." (v"..definition.version..")",function()
   self:editMode(data,{schemaVersion=1,id="",name="",description="",instructions="",enabled=true,implementation=definition.key,
    implementationVersion=definition.version,formats=if definition.formats.one_vs_one then {"one_vs_one"} else {},selection={policy="AnyCompatibleWorld"},rules={},worldOverrides={},privateOverrides={},goals={}},0)
  end)
 end
end

function Dialog:editMode(data,mode,revision)
 self:releaseWorkspace()
 self:clear()
 local implementation
 for _,entry in data.implementations do
  if entry.key==mode.implementation and entry.version==mode.implementationVersion then implementation=entry;break end
 end
 if not implementation then
  self:label("The registered rule schema is unavailable.")
  self:action("Back to Modes",function() self:openGames() end)
  return
 end
 self.header.Visible=false;self.list.Visible=false;self.status.Visible=false;self.close.Visible=false
 self.panelLimit.MaxSize=Vector2.new(1020,730)
 self.modeWorkspace=ModeWorkspace.new(self,data,mode,revision,implementation)
end

function Dialog:openGames(message,force)
 if not self:hide(force) then return end
 self:clear()
 self.frame.Visible=true;self.title.Text="GAMES  /  ARENA"
 self:send("ArenaGames",nil,function(response)
  self:showGames(response)
  self.status.Text=message or ""
 end)
end

function Dialog:openTest(document,legacy,friends)
 if not self:hide() then return end
 self:clear();self.frame.Visible=true;self.status.Text=""
 self.title.Text="SAVE & PLAY TEST"
 self:action("Legacy Save & Play",function() self:hide();legacy() end)
 if friends then self:action("Play With Friends",function() friends(self) end) end
 if not self.request then return end
 self:send("ArenaTestOptions",{document=document},function(response)
  if #response.modes==0 then self:label("Arena game-mode testing requires a playable game mode.") end
  for _,mode in response.modes do
   local source=if mode.builtin then " / default rules" elseif mode.draftRevision then " / draft "..mode.draftRevision else " / published"
   self:action(mode.name..source,function() self:testFormats(document,mode,response.participants) end)
  end
 end)
end

function Dialog:testFormats(document,mode,participants)
 self:clear()
 self.title.Text=mode.name.." / TEST FORMAT"
 for _,formatId in keys(mode.formats) do
  local format=mode.formats[formatId]
  if format.eligible then
   self:action(caption(formatId),function() self:testConfiguration(document,mode,formatId,participants) end)
  else
   self:label(caption(formatId).." / "..table.concat(format.issues,"; "))
  end
 end
end

function Dialog:testConfiguration(document,mode,formatId,participants)
 self:clear()
 self.title.Text=mode.name.." / "..caption(formatId)
 local format=mode.formats[formatId]
 local slots={}
 local slotNumber=0
 local choices={{name="Empty"}}
 for _,participant in participants do table.insert(choices,participant) end
 local teams=if format.maxPlayers then {individual=format.maxPlayers} else format.teams
 for _,team in keys(teams) do
  self:label(if format.maxPlayers then "Individual participants ("..format.minPlayers.."–"..format.maxPlayers..")" else "Team "..team)
  for index=1,teams[team] do
   slotNumber+=1
   local id="slot_"..slotNumber
   local selected=1
   self:action("Slot "..index.." / Empty",function(control)
    selected=selected%#choices+1
    local choice=choices[selected]
    slots[id]=if choice.kind then {id=id,team=if format.maxPlayers then nil else team,kind=choice.kind,userId=choice.userId,tankId=choice.tankId} else nil
    control.Text="Slot "..index.." / "..choice.name
   end)
  end
 end
 local rules={}
 for _,id in keys(format.defaults or {}) do
  if mode.rules[id] then self:rule(id,mode.rules[id],format.defaults[id],rules)
  else self:label(caption(id).." / "..tostring(format.defaults[id])) end
 end
 self:action("Start Arena Test",function()
  local selected={}
  for _,id in keys(slots) do table.insert(selected,slots[id]) end
  self:send("ArenaTestStart",{document=document,mode={id=mode.id,version=mode.version,draftRevision=mode.draftRevision},
   format=formatId,rules=rules,participants=selected},function(response)
    self:showMatch(response.match,response.developer)
    if response.match.state~="Results" and self.onTestJoin then self.onTestJoin() end
   end,function(response)
    pcall(self.request,"ArenaTestReturn",{matchId=response.match.id})
   end)
 end)
end

function Dialog:showMatch(match,developer)
 self.testing=match.id
 if not self.hud and self.onTestJoin then
  local player=game:GetService("Players").LocalPlayer
  self.hud=make("ScreenGui",player:WaitForChild("PlayerGui"),{Name="ArenaTestHUD",DisplayOrder=111,ResetOnSpawn=false,
   ScreenInsets=Enum.ScreenInsets.CoreUISafeInsets})
  self.frame.Parent=self.hud
 end
 local function resize()
  if not self.hud then return end
  local results=match.state=="Results"
  self.frame.Size=if results then UDim2.fromScale(1,1) else UDim2.new(.48,0,.52,0)
  self.frame.Position=if results then UDim2.fromScale(0,0) else UDim2.fromScale(.52,0)
 end
 resize()
 self:clear()
 self.title.Text="ARENA TEST"
 local summary=self:label(MatchView.summary(match))
 local restart=self:action("Restart Match",function()
  self:send("ArenaTestRestart",{matchId=match.id},function(response)
   self:showMatch(response.match,developer)
   if response.match.state~="Results" and self.onTestJoin then self.onTestJoin() end
  end,function(response) pcall(self.request,"ArenaTestReturn",{matchId=response.match.id}) end)
 end)
 restart.Visible=match.state=="Results"
 self:action("Return to World Editor",function()
  self:send("ArenaTestReturn",{matchId=match.id},function() self.testing=nil;self:hide() end)
 end)
 if developer then
  self:action("Developer Diagnostics",function()
   self:send("ArenaTestDiagnostics",{matchId=match.id},function(response)
    self:clear();self.title.Text="ARENA TEST DIAGNOSTICS"
    self:action("Back to Test",function() self:showMatch(match,developer) end)
    self:label(MatchView.diagnostics(response.diagnostics))
   end)
  end)
 end
 local epoch=self.epoch
 local function poll()
  if self.epoch~=epoch or summary.Parent~=self.list or match.state=="Results" then return end
  if not self.busy then
   local ok,response=pcall(self.request,"ArenaTestState",{matchId=match.id})
   if self.epoch~=epoch or summary.Parent~=self.list then return end
   if ok and response and response.ok then
    match=response.match
    resize()
    summary.Text=MatchView.summary(match)
    restart.Visible=match.state=="Results"
   else
    self.status.Text=if ok and response then response.message else "Arena test status unavailable"
    return
   end
  end
  if match.state~="Results" then task.delay(.5,poll) end
 end
 if match.state~="Results" then task.delay(.5,poll) end
end

return Dialog
