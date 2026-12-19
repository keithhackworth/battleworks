local Teams=require(game.ReplicatedStorage.Shared.ArenaTeams)
local MenuStyle=require(script.Parent.UI.InteractionStyle)
local Palette=require(script.Parent.UI.Theme).palettes.Engineering
-- One simulator client, with the existing shell for leaving/rejoining the arena.
local Client={}
function Client.start(inLab,legacyCase)
 local Players=game:GetService("Players")
 local UIS=game:GetService("UserInputService")
 local Actions=game:GetService("ContextActionService")
 local GuiService=game:GetService("GuiService")
 local network=game.ReplicatedStorage:WaitForChild("TankNetwork")
 local remote=network:WaitForChild("RoyaleControl")
 local startsAtHome=not inLab and network:GetAttribute("StartInMenu")==true
 local grounds=if not inLab then require(script.Parent.UI.TrainingGrounds) else nil
 local editorAccess=if startsAtHome then require(script.Parent.UI.WorldEditorAccess) else nil
 local sprintRemote=network:WaitForChild("RoyaleSprint")
 local labRemote=network:FindFirstChild("InnovationLabTravel")
 local arena=workspace:WaitForChild("Arena")
 if not inLab then require(script.Parent.PlaygroundPresentation).start(arena) end
 local reading,shell,gameplay,experiment,ownedSelection,destination
 local sessionActive=false
 local privateActive=false
 local platformRide=require(script.Parent.MovingPlatformRide).new(workspace)
 local platformStep=game:GetService("RunService").PreSimulation:Connect(function()
  platformRide:step(if reading and reading.mode=="OnFoot" and sessionActive then Players.LocalPlayer.Character else nil)
 end)
 local session=require(script.Parent.shell.GameplaySession).new(function(action,requestId)
  local joining=action=="Enter"
  remote:FireServer(if joining then "Join"else "Menu",requestId,
   if joining then (if inLab then experiment else ownedSelection) else reading and reading.selected,if joining then destination else reading and reading.epoch)
 end)
 if not inLab and not startsAtHome then session.mode="Battle" end -- Compatibility with older arena servers.
 local function request(action, source)
  session.requestId+=1;remote:FireServer(action,session.requestId,reading and reading.selected,reading and reading.epoch,source)
 end
 local battle=require(script.Parent.BattleClient).new(function()request("Exit")end,{royale=true})
 local playerGui=Players.LocalPlayer:WaitForChild("PlayerGui")
 local gui=Instance.new("ScreenGui");gui.Name="RoyaleOnFoot";gui.ResetOnSpawn=false;gui.ScreenInsets=Enum.ScreenInsets.CoreUISafeInsets;gui.Parent=playerGui
 local hint=Instance.new("TextLabel");hint.Size=UDim2.new(1,-40,0,48);hint.Position=UDim2.new(0,20,0,8);hint.BackgroundColor3=Palette.Panel;hint.BackgroundTransparency=.2;hint.TextColor3=Color3.fromRGB(237,239,224);hint.TextSize=16;hint.TextWrapped=true;MenuStyle.text(hint,"Body",Palette.TextPrimary);hint.Parent=gui
 hint.Text=(if inLab then "INNOVATION LAB" else "THE PLAYGROUND").." • Hold Shift to run • E / controller X / touch prompt to enter a nearby tank"
 local chat=if not inLab then require(script.Parent.PlaygroundChat).new(playerGui,battle.inputController,"BattleRoyale") else nil
 local navigation=Instance.new("ScreenGui");navigation.Name="RoyaleNavigation";navigation.ResetOnSpawn=false;navigation.ScreenInsets=Enum.ScreenInsets.CoreUISafeInsets;navigation.Parent=playerGui
 gameplay={}
 local shifts={}
 local function stopSprint()
  if next(shifts)==nil then return end
  table.clear(shifts)
  if reading and reading.mode=="OnFoot" then sprintRemote:FireServer(false,reading.revision)end
 end
 function gameplay:canCycleTestTank()
  local controls=battle.inputController
  return sessionActive and controls.focused and not controls.menuOpen and not controls.textEntryActive and not controls.studioDemoOpen and not battle:isBunnyEditorOpen()
 end
 function gameplay:setActive(enabled)
  sessionActive=enabled
  if not enabled then stopSprint()end
  battle:setActive(enabled)
  if chat then chat:setActive(enabled) end
  navigation.Enabled=enabled;gui.Enabled=enabled and (not reading or reading.mode=="OnFoot")
 end
 local function garageRequest(...)
 local garage=network:FindFirstChild("GarageConfiguration")
 if not garage then return {ok=false,message="Garage unavailable in this session."} end
 return garage:InvokeServer(...)
end
 local invokeWorld=require(script.Parent.shell.WorldRequest)
 local function worldRequest(action,payload)
  return invokeWorld(network,action,payload)
 end
 local function ensureShell()
  if not shell then
   shell=require(script.Parent.shell.ApplicationShell).new(playerGui,arena,session,gameplay,nil,function()return game.ReplicatedStorage:FindFirstChild("BattleWorksEditorAssets")end,worldRequest,{
    royale=true,garageRequest=garageRequest,legacyCase=if startsAtHome then nil else legacyCase,
    onHome=if startsAtHome then grounds.openHome else nil,
    integratedEditor=startsAtHome,
    joinSandbox=if not inLab then function()
     destination="WorldSandbox"
     local joined=session:join()
     destination=nil
     return joined
    end else nil,
    joinArenaTest=if not inLab then function()
     destination="ArenaEditorTest"
     local joined=session:join()
     destination=nil
     return joined
    end else nil,
    labTravel=if labRemote then function(action)labRemote:FireServer(action)end else nil,
    selectExperiment=if inLab then function(id)experiment=id;session:join()end else nil,
   })
  end
  return shell
 end
 local menu=Instance.new("TextButton");menu.Name="RoyaleMainMenu";menu.Text=if inLab then "Tech Catalog" else "Main Menu";MenuStyle.gameplayMenu(menu);MenuStyle.paintAction(menu,"Secondary",Palette);menu.Parent=navigation
 local function refreshMenu()
  local hasCase=playerGui:GetAttribute("BattleWorksCaseActive")==true or playerGui:GetAttribute("BattleWorksLegacyCaseActive")==true
  menu.Visible=not hasCase or menu.Text=="Motor Pool"
  local left=if hasCase then 136 else 20
  hint.Position=UDim2.fromOffset(left,8)
  hint.Size=UDim2.new(1,-left-20,0,48)
 end
 playerGui:GetAttributeChangedSignal("BattleWorksCaseActive"):Connect(refreshMenu)
 playerGui:GetAttributeChangedSignal("BattleWorksLegacyCaseActive"):Connect(refreshMenu)
 refreshMenu()
 local execution=network:FindFirstChild("PlaygroundBWExecution")
 if execution then
  local toggle=Instance.new("TextButton")
  toggle.Name="PlaygroundBWExecution";toggle.Position=UDim2.fromOffset(12,108);toggle.Size=UDim2.fromOffset(120,44)
  toggle.BackgroundColor3=menu.BackgroundColor3;toggle.TextColor3=menu.TextColor3;toggle.Font=menu.Font;toggle.TextSize=14
  toggle.Selectable=true;toggle.Parent=navigation
  local function refresh()
   toggle.Text="BW Execution: "..(if execution:GetAttribute("Enabled") then "ON" else "OFF")
  end
  execution:GetAttributeChangedSignal("Enabled"):Connect(refresh)
  toggle.Activated:Connect(function() execution:FireServer(not execution:GetAttribute("Enabled")) end)
  refresh()
 end
 local scoreboard=Instance.new("Frame")
 scoreboard.Name="PlaygroundScoreboard";scoreboard.Position=UDim2.fromOffset(12,if execution then 158 else 110)
 scoreboard.Size=UDim2.new(0,246,.25,0);scoreboard.BackgroundColor3=menu.BackgroundColor3
 scoreboard.BackgroundTransparency=.15;scoreboard.BorderSizePixel=0;scoreboard.Visible=false;scoreboard.Parent=navigation
 local scoreSize=Instance.new("UISizeConstraint");scoreSize.MaxSize=Vector2.new(246,146);scoreSize.Parent=scoreboard
 local function scoreLabel(parent,name)
  local label=Instance.new("TextLabel")
  label.Name=name;label.BackgroundTransparency=1;MenuStyle.text(label,"Telemetry",Palette.TextPrimary)
  label.TextColor3=menu.TextColor3;label.TextXAlignment=Enum.TextXAlignment.Left
  label.TextYAlignment=Enum.TextYAlignment.Top;label.Parent=parent
  return label
 end
 local heading=scoreLabel(scoreboard,"ScoreboardHeading")
 heading.Position=UDim2.fromOffset(8,5);heading.Size=UDim2.new(1,-16,0,18)
 heading.Text=string.format("%-17s %5s %6s","Tank / Player","Kills","Deaths")
 local scroll=Instance.new("ScrollingFrame")
 scroll.Position=UDim2.fromOffset(0,24);scroll.Size=UDim2.new(1,0,1,-24)
 scroll.BackgroundTransparency=1;scroll.BorderSizePixel=0;scroll.ScrollBarThickness=4
 scroll.ScrollingDirection=Enum.ScrollingDirection.Y;scroll.Parent=scoreboard
 local scores=scoreLabel(scroll,"ScoreboardRows")
 scores.Position=UDim2.fromOffset(8,0)
 local scoreRevision
 local function showScores(battles,revision,tankScores)
  if inLab or revision==nil or revision==scoreRevision or not battles then return end
  scoreRevision=revision
  local roster={}
  for _,score in tankScores or {} do table.insert(roster,score)end
  for _,battleState in battles do
   local score=battleState.score
   if score then table.insert(roster,{name="@"..score.name,kills=score.kills,deaths=score.deaths})end
  end
  table.sort(roster,function(a,b)
   if a.kills~=b.kills then return a.kills>b.kills end
   if a.deaths~=b.deaths then return a.deaths<b.deaths end
   return a.name<b.name
  end)
  local lines={}
  for i,score in roster do lines[i]=string.format("%-17s %5d %6d",score.name:sub(1,17),score.kills,score.deaths)end
  scores.Text=table.concat(lines,"\n")
  local height=#lines*17+3
  scores.Size=UDim2.new(1,-16,0,height);scroll.CanvasSize=UDim2.fromOffset(0,height)
  scoreboard.Visible=#lines>0
 end
 local notice=Instance.new("TextLabel");notice.Name="RoyaleNotice";notice.Position=UDim2.fromOffset(144,60);notice.Size=UDim2.new(1,-164,0,60);MenuStyle.surface(notice);notice.TextColor3=Color3.fromRGB(255,224,163);notice.Font=Enum.Font.GothamMedium;notice.TextSize=16;notice.TextWrapped=true;notice.Visible=false;notice.Parent=navigation
 if not inLab and arena:GetAttribute("PlaygroundLoadFailed") then
  notice.Text="The saved Playground could not be loaded. The default arena is open.";notice.Visible=true
 end
 local function home()
  if privateActive then
   privateActive=false
   session:leave()
   return
  end
  if startsAtHome and shell and shell.playtest then shell.exitBattle();return end
  if startsAtHome and grounds.openHome() then return end
  local ok,result=pcall(function() ensureShell().home() end)
  if not ok then
   warn("BattleWorks could not open the menu: "..tostring(result))
   notice.Text="Could not open the menu. Try again.";notice.Visible=true
   return
  end
  gameplay:setActive(false)
 end
 local modeSwitch=Instance.new("TextButton");modeSwitch.Name="PlaygroundControlMode";modeSwitch.AnchorPoint=Vector2.new(.5,1);modeSwitch.Position=UDim2.new(.5,0,1,-MenuStyle.spacing.md);modeSwitch.Size=UDim2.new(.42,0,0,MenuStyle.metrics.footer);MenuStyle.paintAction(modeSwitch,"Selection",Palette);modeSwitch.TextWrapped=true;modeSwitch.Visible=false;modeSwitch.Parent=navigation
 local currentMode="Manual"
 local inConfigurationZone=false
 local modePending=false
 local function showMode(mode,zone,team,teamName)
  currentMode=mode or "Manual"
  inConfigurationZone=zone~=nil
  local canSwitch=reading~=nil and (reading.canSwitchMode==true or reading.personality~=nil)
  modeSwitch.Active=canSwitch;modeSwitch.Selectable=canSwitch
  modeSwitch.Visible=reading~=nil and reading.mode=="Tank" and (reading.canSwitchMode==true or reading.personality~=nil or team~=nil)
  modeSwitch.Text=(if currentMode=="Auto"then "AUTO  ●  |  Manual"else "Auto  |  ●  MANUAL").."\n"..(reading and (reading.personality or reading.tankName) or "")
  if inConfigurationZone then modeSwitch.Text="MANUAL\nDrive clear for Auto" end
  if team then
   if not (reading.canSwitchMode or reading.personality) then modeSwitch.Text=string.upper(currentMode) end
   modeSwitch.Text="TEAM · "..Teams.name({[team]=teamName},team).."\n"..modeSwitch.Text
  end
  modeSwitch.TextColor3=if team then Teams.color(team) else Palette.OnSelection
  modeSwitch.BackgroundColor3=if currentMode=="Auto"then Color3.fromRGB(37,96,64)else Color3.fromRGB(35,67,93)
 end
 modeSwitch.Activated:Connect(function()
  if modePending or (inConfigurationZone and currentMode~="Auto") or not reading or reading.mode~="Tank"or not (reading.canSwitchMode or reading.personality) then return end
  modePending=true
  battle.inputController:release()
  if currentMode=="Auto" then request("Manual")
  elseif reading.canRunEditorDraft then
   local seat=reading
   modePending=false
   battle:prepareAuto(function(source)
    if reading~=seat or modePending then return end
    modePending=true
    request("Auto",source)
   end)
  else request("Auto") end
 end)
 local courseRemote=network:FindFirstChild("ProvingGroundsAction")
 local coursePanel,courseLabel,courseRestart,courseReturn
 if courseRemote then
  coursePanel=Instance.new("Frame");coursePanel.Name="ProvingGroundsHUD"
  coursePanel.AnchorPoint=Vector2.new(1,0);coursePanel.Position=UDim2.new(1,-12,0,96)
  coursePanel.Size=UDim2.fromOffset(270,108);coursePanel.BackgroundColor3=Color3.fromRGB(20,42,55)
  coursePanel.Visible=false;coursePanel.Parent=navigation
  local corner=Instance.new("UICorner");corner.CornerRadius=UDim.new(0,8);corner.Parent=coursePanel
  courseLabel=Instance.new("TextLabel");courseLabel.Size=UDim2.new(1,-12,0,62);courseLabel.Position=UDim2.fromOffset(6,0)
  courseLabel.BackgroundTransparency=1;courseLabel.TextColor3=menu.TextColor3;courseLabel.TextSize=14
  courseLabel.Font=Enum.Font.GothamMedium;courseLabel.TextWrapped=true;courseLabel.Parent=coursePanel
  local function actionButton(name,action,x)
   local button=Instance.new("TextButton");button.Name=name;button.Text=name;button.Position=UDim2.fromOffset(x,65)
   button.Size=UDim2.fromOffset(122,36);button.BackgroundColor3=menu.BackgroundColor3
   button.TextColor3=menu.TextColor3;button.Font=menu.Font;button.TextSize=13;button.Parent=coursePanel
   button.Activated:Connect(function()
    if coursePanel.Visible and reading and reading.mode=="Tank" then courseRemote:FireServer(action,reading.selected,reading.epoch) end
   end)
   return button
  end
  courseRestart=actionButton("Restart Course","Restart",6)
  courseReturn=actionButton("Leave Course","Return",140)
 end
 network:WaitForChild("Snapshot").OnClientEvent:Connect(function(states,battles,revision,tankScores)
  showScores(battles,revision,tankScores)
  local own=reading and reading.selected and states[reading.selected]
  if own and own.controlEpoch==reading.epoch then showMode(own.controlMode,own.configurationZone,own.arenaTeam,own.arenaTeamName)end
  if coursePanel then
   local progress=own and own.controlEpoch==reading.epoch and own.course
   coursePanel.Visible=progress~=nil and progress~=false
   if progress then
    local details=if progress.phase=="Moving Target Range" then string.format("  •  Hits %d/%d",progress.hits,progress.required)
     elseif progress.phase=="Ravine Crossing" and progress.bridgeTotal then string.format("  •  Gates %d/%d",progress.bridgePassed,progress.bridgeTotal) else ""
    courseLabel.Text=string.format("%s  •  %.1fs%s%s",progress.phase,progress.elapsed,details,if progress.destination then "\n"..progress.destination else "")
    if progress.reward then
     local reward=progress.reward
     courseLabel.Text..="\n"..(reward.reason or (if reward.status=="Settled"
      then string.format("+%d credits  •  +%d XP",reward.credits,reward.xp) else "Rewards pending"))
    end
    courseRestart.Text=if progress.phase=="Complete" then "Replay" else "Restart Course"
    courseReturn.Text=if progress.phase=="Complete" then "Return to Playground" else "Leave Course"
   end
  end
 end)
 menu.Activated:Connect(home)
 gameplay:setActive(not inLab and not startsAtHome)
 if inLab then ensureShell()
 elseif legacyCase and not startsAtHome and session:canControl() then ensureShell().manager:show("Battle") end
 if labRemote then labRemote.OnClientEvent:Connect(function(message)
  if not shell then return end
  local screen=shell.manager:get(shell.manager.current)
  if screen.setStatus then screen:setStatus(message) end
 end) end
 remote.OnClientEvent:Connect(function(nextReading)
  if type(nextReading)~="table" or type(nextReading.revision)~="number" or nextReading.revision~=nextReading.revision or (reading and nextReading.revision<reading.revision)then return end
  local requestId=nextReading.requestId
  -- Shared request IDs fence canceled menu/join transitions independently of
  -- the tank's control lease and occupancy revision.
  if requestId~=session.requestId or (session.mode=="Menu" and nextReading.mode~="Menu")then return end
  local control=nextReading
  if nextReading.mode=="Menu"then control=table.clone(nextReading);control.mode="OnFoot"end
  local sameLease=reading and nextReading.revision==reading.revision
  -- A server can acknowledge an idempotent Join without changing the
  -- lease. Reapply that lease when a new request was actually acknowledged.
  if sameLease and (requestId==reading.requestId or nextReading.mode~=reading.mode) then return end
  if not battle:setControl(control,sameLease) then return end
  notice.Text=nextReading.message or "";notice.Visible=notice.Text~=""
  reading=nextReading
  if grounds then menu.Text=if grounds.returnDestination()=="motor_pool" then "Motor Pool" else "Main Menu";refreshMenu() end
  if coursePanel then coursePanel.Visible=false end
  if reading.mode~="OnFoot"then stopSprint()end
  modePending=false
  showMode(reading.controlMode,nil,reading.arenaTeam,reading.arenaTeamName)
  if not session:receive(requestId,nextReading.mode~="Menu",nextReading.message)then return end
  if nextReading.mode=="Menu"then privateActive=false;gameplay:setActive(false)else gameplay:setActive(true)end
  gui.Enabled=nextReading.mode=="OnFoot";navigation.Enabled=nextReading.mode~="Menu"
 end)
 Actions:BindActionAtPriority("BattleWorksSprint",function(_,state,input)
  if state==Enum.UserInputState.Cancel then stopSprint();return Enum.ContextActionResult.Pass end
  if state==Enum.UserInputState.End and shifts[input.KeyCode] then
   shifts[input.KeyCode]=nil
   if next(shifts)==nil and reading and reading.mode=="OnFoot" then sprintRemote:FireServer(false,reading.revision)end
   return Enum.ContextActionResult.Sink
  end
  local controls=battle.inputController
  if state~=Enum.UserInputState.Begin or not gui.Enabled or not reading or reading.mode~="OnFoot"
   or UIS:GetFocusedTextBox() or controls.textEntryActive or controls.menuOpen or controls.studioDemoOpen then return Enum.ContextActionResult.Pass end
  local wasSprinting=next(shifts)~=nil
  shifts[input.KeyCode]=true
  if not wasSprinting then sprintRemote:FireServer(true,reading.revision)end
  return Enum.ContextActionResult.Sink
 end,false,3000,Enum.KeyCode.LeftShift,Enum.KeyCode.RightShift)
 UIS.WindowFocusReleased:Connect(stopSprint)
 UIS.TextBoxFocused:Connect(stopSprint)
 GuiService.MenuOpened:Connect(stopSprint)
 -- Keep the seated exit action ahead of Roblox world/UI bindings after focus is restored.
 Actions:BindActionAtPriority("BattleWorksExitTank",function(_,state)
  local controls=battle.inputController
  if state~=Enum.UserInputState.Begin or session.mode~="Battle" or not reading or not reading.selected
   or not controls.focused or controls.menuOpen or controls.studioDemoOpen or battle:isBunnyEditorOpen()
   or UIS:GetFocusedTextBox() or controls.textEntryActive then return Enum.ContextActionResult.Pass end
  request("Exit")
  return Enum.ContextActionResult.Sink
 end,false,3000,Enum.KeyCode.F,Enum.KeyCode.ButtonB)
 UIS.InputBegan:Connect(function(event,processed)
  if processed or event.KeyCode~=Enum.KeyCode.N or not reading or not reading.sandbox
   or session.mode~="Battle" or UIS:GetFocusedTextBox() or battle:isBunnyEditorOpen() or not gameplay:canCycleTestTank() then return end
  local previous=UIS:IsKeyDown(Enum.KeyCode.LeftShift) or UIS:IsKeyDown(Enum.KeyCode.RightShift)
  request(if previous then "SandboxPrevious" else "SandboxNext")
 end)
 local worldSession=not inLab and network:FindFirstChild("BattleSession")
 if worldSession then
  worldSession.OnClientEvent:Connect(function(requestId,_,message)
   if requestId~=0 or not shell then return end
   local editor=shell.manager.screens.WorldEditor
   if editor and editor.library then editor.library.status.Text=message end
   shell.manager:get("Lobby"):setStatus(false,message)
  end)
 end
 request("Sync")
 if startsAtHome and network:GetAttribute("WorldSandboxArrival")==true then
  task.spawn(function()
   local ok,result=pcall(worldRequest,"Bootstrap")
   if ok and result.ok and result.launch and result.sandbox and session.mode=="Menu" then
    ensureShell().playWorld(result.document,result.revision,true)
   else
    ensureShell().manager:get("Lobby"):setStatus(false,if ok and result.message then result.message else "Could not load the saved sandbox. Open World Editor and try again.")
   end
  end)
 end
 if grounds then
  grounds.registerPrivate(function()
   if session.mode~="Menu" then return false,"Return to the menu first." end
   destination="ArenaPrivate"
   local joined=session:join()
   privateActive=joined==true
   destination=nil
   return joined
  end)
  grounds.register(function(tankId)
   if session.mode=="Menu" then
    ownedSelection=tankId;destination="TrainingGrounds"
    session:join()
    ownedSelection=nil;destination=nil
   end
   return true
  end, if startsAtHome then function()
   if session.mode~="Menu" then
    session:leave()
    gameplay:setActive(false)
   end
  end else nil)
 end
 if editorAccess then
  editorAccess.register(function(parent)
   if session.mode~="Menu" then session:leave() end
   gameplay:setActive(false)
   local ok,reason=pcall(function() ensureShell():openEditor(parent) end)
   if not ok and shell then shell:hide() end
   return ok,reason
  end,function()
   if shell then shell:hide() end
  end,function(proceed)
   local editor=shell and shell.manager.screens.WorldEditor
   if editor and editor.active then editor:confirmLeave(proceed) else proceed() end
  end)
 end
 local platformDeparture
 platformDeparture=Players.PlayerRemoving:Connect(function(player)
  if player~=Players.LocalPlayer then return end
  platformStep:Disconnect()
  platformDeparture:Disconnect()
 end)
 return {battle=battle,request=request,gui=gui,navigation=navigation,chat=chat,session=session,home=home,getShell=function()return shell end,modeSwitch=modeSwitch}
end
return Client
