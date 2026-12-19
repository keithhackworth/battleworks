local UIS=game:GetService("UserInputService")
local Formats=require(game.ReplicatedStorage.Shared.ArenaFormats)
local Components=require(game.ReplicatedStorage.Shared.ComponentCatalog)
local ModeFields=require(script.Parent.ArenaModeFields)
local ModeWorkspace=require(script.Parent.ArenaModeWorkspace)
local Style=require(script.Parent.Parent.UI.InteractionStyle)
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
 local control=make("TextButton",parent,{Text=label,TextSize=14,Size=UDim2.new(1,-8,0,30)})
 Style.control(control,"panel")
 return control
end

function Dialog.new(parent,request)
 local self=setmetatable({request=request,epoch=0,parent=parent},Dialog)
 self.frame=make("Frame",parent,{Name="ArenaEditorModal",Visible=false,Active=true,Size=UDim2.fromScale(1,1),
  BackgroundColor3=Skin.recess,BackgroundTransparency=.25,ZIndex=24})
 local outside=make("TextButton",self.frame,{Name="CancelOutside",Text="",ZIndex=1,BackgroundTransparency=1,Size=UDim2.fromScale(1,1)})
 outside.Activated:Connect(function() if not self.testing and not self.editingGameDetails and not self.editingGameRules then self:hide() end end)
 local panel=Skin.inset(self.frame,"ArenaEditorPanel")
 panel.BackgroundColor3=Style.navy
 self.panel=panel
 panel.Active=true
 panel.ZIndex=outside.ZIndex+1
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
 self:endRulesLayout()
 if self.possessionShortcut then self.possessionShortcut:Disconnect();self.possessionShortcut=nil end
 self.epoch+=1
 self.frame.Visible=false
 self.editingGlobal=nil
 self.editingGameDetails=nil
 self.editingGameRules=nil
 self.close.Text="Close"
 self.busy=false
 if self.testing then
  local id=self.testing
  self.testing=nil
  task.spawn(function() pcall(self.request,"ArenaTestReturn",{matchId=id}) end)
 end
 MatchView.destroyMarker(self.raceMarker);self.raceMarker=nil
 if self.testDetailsConnection then self.testDetailsConnection:Disconnect();self.testDetailsConnection=nil end
 if self.testResizeConnection then self.testResizeConnection:Disconnect();self.testResizeConnection=nil end
 if self.hud then
  self.frame.Parent=self.parent
  self.frame.Size=UDim2.fromScale(1,1);self.frame.Position=UDim2.fromScale(0,0)
  self.hud:Destroy();self.hud=nil;self.scoreBar=nil
  self.testDetails=nil
  self.frame.BackgroundTransparency=.25
  self.panelLimit.MaxSize=Vector2.new(700,730)
  self.list.Size=UDim2.new(1,-16,1,-113)
  self.list.Visible=true;self.status.Visible=true;self.close.Visible=true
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

function Dialog:beginRulesLayout(detail,showType)
 if not detail then self.editingGameRules=true end
 self.panelLimit.MaxSize=if detail then Vector2.new(784,760) else Vector2.new(1320,900)
 self.title.TextSize=17
 self.title.TextColor3=Skin.gold
 self.header.Size=UDim2.new(1,-16,0,37)
 self.close.BackgroundColor3=Skin.active
 self.ruleSaveStatus=make("TextLabel",self.panel,{Text="",TextColor3=Skin.ink,Font=Skin.font,TextSize=13,
  TextXAlignment=Enum.TextXAlignment.Left,TextTruncate=Enum.TextTruncate.AtEnd,BackgroundTransparency=1,
  Position=UDim2.new(0,10,1,-34),Size=UDim2.new(.5,-12,0,28)})
 self.ruleCount=make("TextLabel",self.panel,{Text="",TextColor3=Skin.gold,Font=Skin.font,TextSize=13,
  BackgroundTransparency=1,Position=UDim2.new(1,-344,1,-33),Size=UDim2.fromOffset(100,28)})
 self.ruleFooter=make("Frame",self.panel,{Name="RuleFooter",BackgroundColor3=Skin.olive,BorderSizePixel=0,
  Position=UDim2.new(0,8,1,-40),Size=UDim2.new(1,-16,0,1)})
 if detail then
  self.list.Position=UDim2.fromOffset(12,51)
  self.list.Size=UDim2.new(1,-24,1,-127)
  self.ruleDetailActions=make("Frame",self.panel,{Name="RuleDetailActions",BackgroundTransparency=1,
   Position=UDim2.new(.36,0,1,-33),Size=UDim2.new(.64,-104,0,28)})
  make("UIListLayout",self.ruleDetailActions,{FillDirection=Enum.FillDirection.Horizontal,
   HorizontalAlignment=Enum.HorizontalAlignment.Right,SortOrder=Enum.SortOrder.LayoutOrder,Padding=UDim.new(0,5)})
  self.ruleSaveStatus.Size=UDim2.new(.35,-12,0,28)
  return
 end
 local top=116
 if showType then
  self.ruleType=make("Frame",self.panel,{BackgroundTransparency=1,Position=UDim2.fromOffset(8,48),Size=UDim2.new(1,-16,0,30)})
  top+=34
 end
 self.ruleToolbar=make("Frame",self.panel,{BackgroundTransparency=1,Position=UDim2.fromOffset(8,top-68),Size=UDim2.new(1,-16,0,60)})
 self.ruleNav=make("ScrollingFrame",self.panel,{BackgroundColor3=Color3.fromRGB(20,24,16),BorderSizePixel=0,
  AutomaticCanvasSize=Enum.AutomaticSize.Y,CanvasSize=UDim2.fromOffset(0,0),ScrollBarThickness=3,
  ScrollingDirection=Enum.ScrollingDirection.Y})
 make("UIListLayout",self.ruleNav,{Padding=UDim.new(0,5),SortOrder=Enum.SortOrder.LayoutOrder})
 local function fit()
  local navWidth=math.clamp(math.floor(self.panel.AbsoluteSize.X*.18),94,184)
  self.ruleCount.Visible=self.panel.AbsoluteSize.X>=530
  local reserve=if self.ruleCount.Visible then 352 else 244
  self.ruleSaveStatus.Size=UDim2.new(1,-reserve,0,28)
  self.ruleNav.Position=UDim2.fromOffset(8,top)
  self.ruleNav.Size=UDim2.new(0,navWidth,1,-(top+76))
  self.list.Position=UDim2.fromOffset(navWidth+18,top)
  self.list.Size=UDim2.new(1,-navWidth-26,1,-(top+76))
 end
 self.ruleResize=self.panel:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
 fit()
 return self.ruleNav
end

function Dialog:endRulesLayout()
 if self.objectiveDelete then self.objectiveDelete.root:Destroy();self.objectiveDelete=nil end
 if not self.ruleFooter then return end
 if self.ruleOnExit then self.ruleOnExit();self.ruleOnExit=nil end
 if self.ruleResize then self.ruleResize:Disconnect();self.ruleResize=nil end
 if self.ruleDetailActions then self.ruleDetailActions:Destroy();self.ruleDetailActions=nil end
 self.ruleFooter:Destroy();self.ruleFooter=nil
 self.ruleCount:Destroy();self.ruleCount=nil
 if self.ruleReset then self.ruleReset:Destroy();self.ruleReset=nil end
 self.title.TextSize=10
 self.title.TextColor3=Skin.ink
 self.header.Size=UDim2.new(1,-16,0,27)
 self.close.BackgroundColor3=Skin.recess
 if self.ruleType then self.ruleType:Destroy();self.ruleType=nil end
 if self.ruleToolbar then self.ruleToolbar:Destroy();self.ruleToolbar=nil end
 self.ruleSaveStatus:Destroy();self.ruleSaveStatus=nil;self.ruleReadiness=nil
 if self.ruleNav then self.ruleNav:Destroy();self.ruleNav=nil end
 if self.ruleHelp then self.ruleHelp:Destroy();self.ruleHelp=nil;self.ruleHelpPinned=nil end
 self.panelLimit.MaxSize=Vector2.new(700,730)
 self.list.Position=UDim2.fromOffset(8,37)
 self.list.Size=UDim2.new(1,-16,1,-113)
end

function Dialog:clear(keepScroll)
 self:endRulesLayout()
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

function Dialog:input(label,value,changed,showLabel)
 if showLabel~=false then self:label(label) end
 local field=self:add(make("TextBox",self.list,{Text=tostring(value or ""),PlaceholderText=label,ClearTextOnFocus=false,
  TextColor3=Skin.ink,BackgroundColor3=Skin.recess,BorderSizePixel=0,Font=Skin.font,TextSize=14,Size=UDim2.new(1,-8,0,32)}))
 Style.surface(field,Style.recess)
 field.TextColor3=Style.ink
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
  self:input(if rule.reference then label.." ("..rule.reference..")" else label,value,function(text) values[id]=text end)
 end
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
 for _,template in data.templates or {} do
  self:action("New from "..template.name,function()
   local draft=Data.copy(template)
   draft.id="";draft.selection={policy="AnyCompatibleWorld"}
   self:editMode(data,draft,0)
  end)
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
 self:endRulesLayout()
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

function Dialog:openAuthoredTest(document,authored)
 self:send("ArenaTestOptions",authored,function(response)
  if response.modes[1] then self:testFormats(document,response.modes[1],response.participants,authored,response.developer) end
 end)
end

function Dialog:quickFormats(authored,saveAndLaunch)
 local request=table.clone(authored)
 request.quickTest=true
 self:send("ArenaTestOptions",request,function(response)
  self:clear()
  self.title.Text="MATCH FORMAT"
  local mode=response.modes[1]
  local count=0
  for _,id in keys(mode and mode.formats or {}) do
   if mode.formats[id].eligible then
    count+=1
    self:action(caption(id),function() saveAndLaunch(self,id) end)
   end
  end
  if count==0 then self:label("Review the game’s Setup Checklist for eligible match formats.") end
 end)
end

function Dialog:startQuickTest(authored,format,reportError)
 local epoch=self.epoch
 local function returnTest(response)
  pcall(self.request,"ArenaTestReturn",{matchId=response.match.id})
 end
 self:send("ArenaTestStart",{authoring=authored.authoring,gameId=authored.gameId,worldRevision=authored.worldRevision,
  gameRevision=authored.gameRevision,format=format,quickTest=true},function(response)
  local match=response.match
  if match.state=="Results" or not self.onTestJoin then
   reportError(match.results and match.results.reason or "Arena test could not start.")
   task.spawn(function() returnTest(response) end)
   return
  end
  self.testing=match.id
  self.busy=true
  local function admitted(ok,message)
   if self.epoch~=epoch or self.testing~=match.id then return end
   self.busy=false
   if ok then
    self:showMatch(match,response.developer)
    self.frame.Visible=true
   else
    self:hide(true)
    reportError(message or "Arena test could not start.")
   end
  end
  if self.onTestJoin(admitted)==false then admitted(false) end
 end,returnTest,reportError)
end

function Dialog:openTest(document,sandbox,friends,authored,saveGame)
 if self.busy and not self.frame.Visible then return end
 if not self:hide() then return end
 self:clear();self.frame.Visible=true;self.status.Text=""
 self.title.Text="SAVE & PLAY TEST"
 self:action("Save & Play Sandbox",function() self:hide();sandbox() end)
 if friends then self:action(if authored then "Play With Friends (legacy Arena)" else "Play With Friends",function() friends(self) end) end
 if not self.request then return end
 if authored then
  self:action("Test this game",function()
   if saveGame then self:quickFormats(authored,saveGame) else self:openAuthoredTest(document,authored) end
  end)
  if saveGame then self:action("Save & Play This Game",function() saveGame(self) end) end
 end
 self:action("Choose Arena Game",function(control)
  self:send("ArenaTestOptions",{document=document},function(response)
   control:Destroy()
   if #response.modes==0 then self:label("Arena game-mode testing requires a playable game mode.") end
   for _,mode in response.modes do
    local source=if mode.builtin then " / default rules" elseif mode.draftRevision then " / draft "..mode.draftRevision else " / published"
    self:action(mode.name..source,function() self:testFormats(document,mode,response.participants,nil,response.developer) end)
   end
  end)
 end)
end

function Dialog:testFormats(document,mode,participants,authored,developer)
 self:clear()
 self.title.Text=mode.name.." / TEST FORMAT"
 for _,formatId in keys(mode.formats) do
  local format=mode.formats[formatId]
  if format.eligible then
   self:action(caption(formatId),function() self:testConfiguration(document,mode,formatId,participants,authored,developer) end)
  else
   self:label(caption(formatId).." / "..table.concat(format.issues,"; "))
  end
 end
end

function Dialog:testConfiguration(document,mode,formatId,participants,authored,developer)
 self:clear()
 self.title.Text=mode.name.." / "..caption(formatId)
 local format=mode.formats[formatId]
 local slots={}
 local selectedTank,behavior=1,"Idle"
 local roster=false
 local rosterControls,slotControls,tanks={},{},{}
 if developer and not mode.autonomous then
  for _,participant in participants do if participant.kind=="Player" then table.insert(tanks,participant) end end
  if #tanks>0 then
   roster=true
   local stock=if format.defaults and format.defaults.equipment=="GatlingOnly" then "stock:Rattler" else "stock:Boomer"
   for index,tank in tanks do if tank.tankId==stock then selectedTank=index;break end end
   self:toggle("Fill every spawn and enable possession",true,function(value)
    roster=value
    for _,control in rosterControls do control.Visible=value end
    for _,control in slotControls do control.Visible=not value end
   end)
   table.insert(rosterControls,self:action("Test tank / "..tanks[selectedTank].name,function(button)
    selectedTank=selectedTank%#tanks+1
    button.Text="Test tank / "..tanks[selectedTank].name
   end))
   table.insert(rosterControls,self:action("Unpossessed / Idle",function(button)
    behavior=if behavior=="Idle" then "Bunny" else "Idle"
    button.Text=if behavior=="Idle" then "Unpossessed / Idle" else "Unpossessed / Assigned Bunny program"
   end))
  end
 end
 local slotNumber=0
 local choices={{name="Empty"}}
 for _,participant in participants do table.insert(choices,participant) end
 local teams=if format.maxPlayers then {individual=format.maxPlayers} else format.teams
 for _,team in keys(teams) do
  table.insert(slotControls,self:label(if format.maxPlayers then "Individual participants ("..format.minPlayers.."–"..format.maxPlayers..")" else (mode.teamNames and mode.teamNames[team]) or (if team=="alpha" then "Team A" elseif team=="bravo" then "Team B" else team)))
  for index=1,teams[team] do
   slotNumber+=1
   local id="slot_"..slotNumber
   local selected=1
   table.insert(slotControls,self:action("Slot "..index.." / Empty",function(control)
    selected=selected%#choices+1
    local choice=choices[selected]
    slots[id]=if choice.kind then {id=id,team=if format.maxPlayers then nil else team,kind=choice.kind,userId=choice.userId,tankId=choice.tankId} else nil
    control.Text="Slot "..index.." / "..choice.name
   end))
  end
 end
 for _,control in slotControls do control.Visible=not roster end
 local rules={}
 for _,id in keys(format.defaults or {}) do
  if mode.rules[id] then self:rule(id,mode.rules[id],format.defaults[id],rules)
  else self:label(caption(id).." / "..tostring(format.defaults[id])) end
 end
 self:action("Start Arena Test",function()
  local selected={}
  for _,id in keys(slots) do table.insert(selected,slots[id]) end
  self:send("ArenaTestStart",{document=if authored then nil else document,mode={id=mode.id,version=mode.version,draftRevision=mode.draftRevision},
   authoring=authored and authored.authoring,gameId=authored and authored.gameId,
   worldRevision=authored and authored.worldRevision,gameRevision=authored and authored.gameRevision,
   format=formatId,rules=rules,participants=selected,
   testRoster=if roster then {tankId=tanks[selectedTank].tankId,behavior=behavior} else nil},function(response)
    self:showMatch(response.match,response.developer)
    if response.match.state~="Results" and self.onTestJoin then self.onTestJoin() end
   end,function(response)
    pcall(self.request,"ArenaTestReturn",{matchId=response.match.id})
   end)
 end)
end

function Dialog:showMatch(match,developer)
 if self.possessionShortcut then self.possessionShortcut:Disconnect();self.possessionShortcut=nil end
 self.testing=match.id
 if not self.hud and self.onTestJoin then
  local player=game:GetService("Players").LocalPlayer
  self.hud=make("ScreenGui",player:WaitForChild("PlayerGui"),{Name="ArenaTestHUD",DisplayOrder=111,ResetOnSpawn=false,
   ScreenInsets=Enum.ScreenInsets.CoreUISafeInsets})
  self.frame.Parent=self.hud
  self.scoreBar=MatchView.createScoreBar(self.hud)
  self.scoreBar.Position=UDim2.new(.5,0,0,46)
  self.testDetails=button(self.panel,"Details")
 end
 local expanded=false
 local function resize()
  if not self.hud then return end
  local results=match.state=="Results"
  local clockHeight=MatchView.updateScoreBar(self.scoreBar,match) or 0
  local viewport=self.hud.AbsoluteSize
  local top=78+clockHeight
  local width=math.min(340,math.max(1,viewport.X-2*Style.spacing.sm))
  local height=math.min(350,math.max(40,viewport.Y-top-Style.spacing.sm))
  self.frame.Size=if results then UDim2.fromScale(1,1) else UDim2.fromOffset(width,if expanded then height else 40)
  self.frame.Position=if results then UDim2.fromScale(0,0) else UDim2.new(1,-width,0,top)
  -- Keep the scrolling contents at their expanded height even when hidden.
  -- A collapsed frame is shorter than the legacy footer and header offsets.
  self.list.Size=if results then UDim2.new(1,-16,1,-113)
   else UDim2.new(1,-16,0,math.max(1,math.floor(height*.94)-113))
  self.frame.BackgroundTransparency=if results then .25 else 1
  self.panelLimit.MaxSize=if results then Vector2.new(700,730) else Vector2.new(340,350)
  self.testDetails.Visible=not results
  self.testDetails.Position=UDim2.new(1,-99,0,5)
  self.testDetails.Size=UDim2.fromOffset(91,27)
  self.testDetails.Text=if expanded then "Collapse" else "Details"
  self.testDetails.ZIndex=self.header.ZIndex+1
  self.list.Visible=results or expanded
  self.status.Visible=results or expanded
  self.close.Visible=results or expanded
 end
 self:clear()
 resize()
 if self.testResizeConnection then self.testResizeConnection:Disconnect();self.testResizeConnection=nil end
 if self.hud then self.testResizeConnection=self.hud:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize) end
 if self.testDetailsConnection then self.testDetailsConnection:Disconnect();self.testDetailsConnection=nil end
 if self.testDetails then
  self.testDetailsConnection=self.testDetails.Activated:Connect(function()
   expanded=not expanded
   resize()
  end)
 end
 self.title.Text="ARENA TEST"
 self.raceMarker=MatchView.updateRaceMarker(self.raceMarker,match,self.hud and self.hud.Parent)
 local indicator,previous,nextTank,loadout,showLoadout
 local update
 local function cycle(direction)
  if self.busy or not match.possession or not match.possession.ready or match.state=="Results" then return end
  self:send("ArenaTestPossess",{matchId=match.id,direction=direction},function(response)
   match=response.match
   update()
  end)
 end
 if developer then
  self:action("Developer Diagnostics",function()
   self:send("ArenaTestDiagnostics",{matchId=match.id},function(response)
    self:clear();self.title.Text="ARENA TEST DIAGNOSTICS"
    self:action("Back to Test",function() self:showMatch(match,developer) end)
    self:label(MatchView.diagnostics(response.diagnostics))
   end)
  end)
 end
 if developer and match.possession then
  indicator=self:label("")
  local row=self:add(make("Frame",self.list,{Size=UDim2.new(1,-10,0,44),BackgroundTransparency=1}))
  previous=button(row,if UIS.TouchEnabled then "Previous" else "Previous  Shift+N")
  previous.TextWrapped=true
  previous.Size=UDim2.new(.5,-3,1,0)
  nextTank=button(row,if UIS.TouchEnabled then "Next" else "Next  N")
  nextTank.TextWrapped=true
  nextTank.Size=previous.Size;nextTank.Position=UDim2.new(.5,3,0,0)
  previous.Activated:Connect(function() cycle(-1) end)
  nextTank.Activated:Connect(function() cycle(1) end)
  self:action("Tank equipment & bus",function()
   showLoadout=not showLoadout
   update()
  end)
  loadout=self:label("")
  self.possessionShortcut=UIS.InputBegan:Connect(function(input,processed)
   if processed or input.KeyCode~=Enum.KeyCode.N or not row.Parent or not self.frame.Visible
    or UIS:GetFocusedTextBox() or not (self.canCycleTestTank and self.canCycleTestTank()) then return end
   cycle(if UIS:IsKeyDown(Enum.KeyCode.LeftShift) or UIS:IsKeyDown(Enum.KeyCode.RightShift) then -1 else 1)
  end)
 end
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
 update=function()
  resize()
  summary.Text=MatchView.summary(match)
  self.raceMarker=MatchView.updateRaceMarker(self.raceMarker,match,self.hud and self.hud.Parent)
  restart.Visible=match.state=="Results"
  if indicator then
   local possession=match.possession
   indicator.Visible=possession~=nil
   previous.Parent.Visible=possession~=nil
   loadout.Visible=showLoadout==true and possession~=nil and possession.id~=nil
   if possession then
    if loadout.Visible then
     local weapon=Components[possession.weapon]
     local lines={string.format("%d HP · %s · Unlimited ammo",possession.health or 0,weapon and weapon.DisplayName or "Weapon")}
     for _,part in {"Chassis","Drivetrain","Turret","Computer","Bus"} do
      local item=possession.equipment and Components[possession.equipment[part]]
      if item then table.insert(lines,part.." · "..item.DisplayName) end
     end
     for _,device in keys(possession.bus or {}) do
      local bus=possession.bus[device]
      table.insert(lines,string.format("%s · Bus %d · %g%%",device,bus.bus,bus.allocation))
     end
     loadout.Text=table.concat(lines,"\n")
    end
    local team=possession.team
    local label=if team then (match.teamNames and match.teamNames[team]) or (if team=="alpha" then "Team A" elseif team=="bravo" then "Team B" else team) else "Individual"
    indicator.Text=if possession.id then string.format("%s · %s · %d/%d%s",possession.name or "Test tank",label,
     possession.index,possession.total,if possession.dying then " · Dying" else "") else "Waiting for an available test tank"
   end
  end
 end
 update()
 local epoch=self.epoch
 local function poll()
  if self.epoch~=epoch or summary.Parent~=self.list or match.state=="Results" then return end
  if not self.busy then
   local ok,response=pcall(self.request,"ArenaTestState",{matchId=match.id})
   if self.epoch~=epoch or summary.Parent~=self.list then return end
   if ok and response and response.ok then
    match=response.match
    update()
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
