local UI=script.Parent.Parent.Parent.UI
local Shell=script.Parent.Parent.Parent.shell
local Style=require(UI.InteractionStyle)
local Controls=require(UI.Components.Controls)
local Footlocker=require(UI.Components.Footlocker)
local Palette=require(UI.Theme).palettes.Military
local Landing=require(Shell.ArenaLanding)
local Preview=require(Shell.TankInspectionPreview)
local Shared=game.ReplicatedStorage.Shared
local Vehicles=require(Shared.VehicleComponents)
local Catalog=require(Shared.ComponentCatalog)
local lastPublicTank
local Grounds=require(UI.TrainingGrounds)
local MatchView=require(Shell.ArenaMatchView)
local Format=require(game.ReplicatedStorage.Shared.ArenaFormats)
local Players=game:GetService("Players")
local LocalPlayer=Players.LocalPlayer

local function mount(context)
 local network=game.ReplicatedStorage:FindFirstChild("TankNetwork")
 local remote=network and network:FindFirstChild("PlayerWorlds")
 local garage=network and network:FindFirstChild("GarageConfiguration")
 local interior=Footlocker.interior(context.content)
 local header=Instance.new("Frame")
 header.Name="ArenaHeader";header.Size=UDim2.new(1,0,0,48)
 Style.surface(header,Palette.Panel,Palette.Border,Style.metrics.cardRadius);header.Parent=interior
 local title=Instance.new("TextLabel")
 title.Text="BATTLE ARENA";title.Font=Enum.Font.GothamBold;title.TextSize=17
 Style.text(title,"WindowTitle",Palette.TextPrimary);title.BackgroundTransparency=1;title.TextXAlignment=Enum.TextXAlignment.Left
 title.Size=UDim2.new(1,-172,1,0);title.Position=UDim2.fromOffset(12,0);title.Parent=header
 local editorBack=Instance.new("TextButton")
 editorBack.Name="ReturnToWorldEditor";editorBack.Text="Back to World Editor";editorBack.TextSize=13
 editorBack.AnchorPoint=Vector2.new(1,.5);editorBack.Position=UDim2.new(1,-8,.5,0)
 editorBack.Size=UDim2.fromOffset(145,34);editorBack.Visible=false
 Style.paintAction(editorBack,"Secondary",Palette);editorBack.Parent=header
 context.scope:add(editorBack.Activated:Connect(function()context.router:navigate("world_editor")end))
 local panel=Instance.new("ScrollingFrame")
 panel.Position=UDim2.fromOffset(0,54);panel.Size=UDim2.new(1,0,1,-54)
 panel.CanvasSize=UDim2.fromOffset(0,0)
 panel.AutomaticCanvasSize=Enum.AutomaticSize.Y
 Style.surface(panel,Palette.Window,Palette.Border,Style.metrics.windowRadius)
 panel.ScrollBarThickness=Style.metrics.scrollbar
 panel.ScrollBarImageColor3=Palette.ControlBorder
 panel.ScrollingDirection=Enum.ScrollingDirection.Y
 panel.Parent=interior
 local layout=Instance.new("UIListLayout")
 layout.Padding=UDim.new(0,6);layout.Parent=panel
 local inset=Instance.new("UIPadding");inset.PaddingLeft=UDim.new(0,9);inset.PaddingTop=UDim.new(0,9);inset.Parent=panel
 local state,choices,public
 local publicFormat,publicTank=(context.params and context.params.arenaFormat) or "one_vs_one",(context.params and context.params.tankId) or lastPublicTank
 local queueAgainAttempt,diagnostics,showPublicRules
 local ballotPage,displayedBallot=1,nil
 local invitationPage=false
 local entryView,catalogResult,catalogLoaded=if context.params and context.params.arenaFormat then "Public" else "Home",nil,false
 local pickLoaded=false
 local entryBusy=false
 local backRoute="home"
 local playerGui=LocalPlayer:FindFirstChild("PlayerGui")
 local hud=Instance.new("ScreenGui")
 hud.Name="PrivateArenaHUD";hud.Enabled=false;hud.ResetOnSpawn=false;hud.Parent=playerGui
 context.scope:add(hud)
 local scoreBar=MatchView.createScoreBar(hud)
 local hudPanel=Instance.new("ScrollingFrame")
 hudPanel.Name="ObjectiveProgress";hudPanel.AnchorPoint=Vector2.new(1,0)
 hudPanel.Size=UDim2.new(.46,-10,.44,0);hudPanel.Position=UDim2.new(1,-10,0,50)
 hudPanel.AutomaticCanvasSize=Enum.AutomaticSize.Y;hudPanel.CanvasSize=UDim2.fromOffset(0,0)
 hudPanel.ScrollBarThickness=4;hudPanel.BorderSizePixel=0
 Style.surface(hudPanel,Style.palette(hudPanel).Panel,Style.palette(hudPanel).Border,Style.metrics.controlRadius);hudPanel.Parent=hud
 local limit=Instance.new("UISizeConstraint");limit.MaxSize=Vector2.new(320,240);limit.Parent=hudPanel
 local reading=Instance.new("TextLabel")
 reading.Size=UDim2.new(1,-16,0,0);reading.Position=UDim2.fromOffset(6,5)
 reading.AutomaticSize=Enum.AutomaticSize.Y;reading.TextXAlignment=Enum.TextXAlignment.Left
 reading.TextYAlignment=Enum.TextYAlignment.Top;reading.BackgroundTransparency=1
 reading.TextWrapped=true;Style.text(reading,"Telemetry");reading.Parent=hudPanel
 local active=true
 local raceMarker
 context.scope:add(function() active=false;MatchView.destroyRaceMarker(raceMarker) end)
 local function text(caption,kind)
  local control=Instance.new(kind or "TextLabel")
  control.Size=UDim2.new(1,-12,0,30)
  control.Text=caption;Style.text(control,"Body",Palette.TextPrimary)
  control.TextXAlignment=Enum.TextXAlignment.Left
  if kind=="TextBox" then Style.surface(control,Palette.Input,Palette.ControlBorder,Style.metrics.controlRadius)
  elseif not kind then control.BackgroundTransparency=1 end
  local padding=Instance.new("UIPadding")
  padding.Name="RowPadding";padding.PaddingLeft=UDim.new(0,9);padding.PaddingRight=UDim.new(0,8);padding.Parent=control
  control.Parent=panel
  return control
 end
 local status
 local function send(action,input)
  if not remote then return nil,"Private Arena is unavailable in this session." end
  local invoked,response=pcall(remote.InvokeServer,remote,"ArenaPrivate"..action,input)
  if not invoked or not response or not response.ok then return nil,if invoked and response then response.message else "Private Arena is unavailable." end
  return response
 end
 local function publicRequest(verb,payload)
  if not remote then return end
  local ok,result=pcall(remote.InvokeServer,remote,"ArenaPublic"..verb,payload)
  if active and ok and result and result.ok then return result end
  return nil,ok and result and result.message or "Public matchmaking is unavailable."
 end
 local draw,refresh
 local function publicAct(verb,payload)
  local result,message=publicRequest(verb,payload)
  if not active then return end
  if result then public=result;refresh()
  elseif status then status.Text=message or "Try again." end
 end
 local function act(action,payload)
  local response,reason=send(action,payload)
  if not active then return end
  if response then
   if action=="Invite" and payload and payload.codeOnly then
    refresh()
    if status then status.Text="Invitation code ready. Share it with the intended player." end
    return
   end
   if response.invite then
    local invite=response.invite
    local ok,prompted=pcall(function()
     local social=game:GetService("SocialService")
     if not social:CanSendGameInviteAsync(LocalPlayer,invite.userId) then return false end
     local options=Instance.new("ExperienceInviteOptions")
     options.InviteUser=invite.userId
     options.LaunchData="bw-arena:"..invite.code
     social:PromptGameInvite(LocalPlayer,options)
     return true
    end)
    if not ok or not prompted then
     refresh()
     if status then status.Text="Roblox invitations are unavailable. Share the invitation code with that friend." end
     return
    end
   end
   if action=="Choices" then choices=response
   elseif action=="World" then choices=nil end
   refresh()
   return true
  elseif status then status.Text=reason or "Try again." end
  return false
 end
 local function button(label,callback,role)
  local touch=game:GetService("UserInputService").TouchEnabled
  local control=Controls.button(panel,label,if role=="primary" then "Primary" else "Secondary",callback,{touch=touch})
  control.AutomaticSize=Enum.AutomaticSize.None
  control.Size=UDim2.new(1,-12,0,if touch then Style.metrics.touch else Style.metrics.control)
  control.TextWrapped=true
  control.TextXAlignment=Enum.TextXAlignment.Left
  return control
 end
 local function browseModes()
  invitationPage=false
  panel.CanvasPosition=Vector2.zero
  act("Choices")
 end
 local function showInvitations(lobby)
  button("Back to Lobby",function()
   invitationPage=false
   panel.CanvasPosition=Vector2.zero
   draw()
  end)
  button("Change World or Mode",browseModes)
  text("INVITATION CODES")
  text("Codes expire after 2 minutes and work for the selected account.")
  local connected={}
  for _,player in state.players do connected[player.userId]=player.name end
  for _,invite in lobby.invites do
   local recipient=connected[invite.userId] or tostring(invite.userId)
   text("Code for "..recipient)
   local code=text(invite.code,"TextBox")
   code.TextEditable=false;code.ClearTextOnFocus=false
   button("Revoke code for "..recipient,function() act("Revoke",{userId=invite.userId}) end)
   connected[invite.userId]=nil
  end
  local hasCandidates=false
  for _,player in state.players do
   if not connected[player.userId] then continue end
   local alreadyJoined=false
   for _,member in lobby.members do if member.userId==player.userId then alreadyJoined=true;break end end
   if alreadyJoined then continue end
   hasCandidates=true
   button("Get Code for "..player.name,function() act("Invite",{userId=player.userId,codeOnly=true}) end)
  end
  if state.crossServer then
   local friend=text("","TextBox")
   friend.PlaceholderText="Roblox friend’s username or UserId";friend.ClearTextOnFocus=false
   local function inviteFriend(codeOnly)
    local account=friend.Text:match("^%s*(.-)%s*$")
    if account=="" then status.Text="Enter your friend’s Roblox username or UserId.";return end
    local userId=tonumber(account)
    if not userId then
     local ok,result=pcall(Players.GetUserIdFromNameAsync,Players,account)
     if not active then return end
     if not ok then status.Text="Could not find that Roblox username.";return end
     userId=result
    end
    act("Invite",{userId=userId,codeOnly=codeOnly})
   end
   button("Generate Invitation Code",function() inviteFriend(true) end)
   button("Send Roblox Invite",function() inviteFriend(false) end)
  elseif not hasCandidates and #lobby.invites==0 then
   text("Have the other player join this server, then select them here to get a code.")
  end
 end
 local function tankName(id)
  for _,tank in state.tanks or {} do if tank.kind=="Player" and tank.tankId==id then return tank.name end end
  return "Select an owned tank"
 end
 local function wrapped(caption,kind)
  local control=text(caption,kind)
  control.Size=UDim2.new(1,-12,0,26)
  control.TextWrapped=true
  control.AutomaticSize=Enum.AutomaticSize.Y
  return control
 end
 local function card(candidate,caption,callback)
  local control=wrapped(caption..(if candidate.description and candidate.description~="" then "\n"..candidate.description else ""),
   if callback then "TextButton" else "TextLabel")
  if callback then
   control.Size=UDim2.new(1,-12,0,44)
   control.Activated:Connect(callback)
  end
  if candidate.thumbnail and candidate.thumbnail~="" then
   local thumbnail=Instance.new("ImageLabel")
   thumbnail.BackgroundTransparency=1
   thumbnail.Size=UDim2.fromOffset(76,44)
   thumbnail.Position=UDim2.new(1,-80,0.5,-22)
   thumbnail.Image="rbxassetid://"..candidate.thumbnail
   thumbnail.ScaleType=Enum.ScaleType.Fit
   thumbnail.Parent=control
   control.RowPadding.PaddingRight=UDim.new(0,84)
   control.Size=UDim2.new(1,-12,0,48)
  end
  return control
 end
 local function rulesText(rules,labels)
  local parts={}
  for id,value in rules or {} do
   table.insert(parts,((labels and labels[id]) or id).."  "..(if type(value)=="boolean" then (if value then "Yes" else "No") else tostring(value)))
  end
  table.sort(parts)
  return table.concat(parts,"  ·  ")
 end
 local waitLabel
 local function drawPublic()
  local entry,lobby=public and public.entry,public and public.lobby
  text("PUBLIC MATCHMAKING")
  if public and public.developer then
   button(if diagnostics then "Hide Queue Diagnostics" else "Queue Diagnostics",function()
    if diagnostics then diagnostics=nil;draw();return end
    local result,message=publicRequest("Diagnostics")
    if result then diagnostics=result;draw() elseif status then status.Text=message end
   end)
   if diagnostics then
    for _,id in {"one_vs_one","two_vs_two","three_vs_three","no_teams"} do
     text(Format.label(id).."  /  "..tostring(diagnostics.counts[id] or 0).." directory entries")
    end
    for index=#diagnostics.history,math.max(1,#diagnostics.history-7),-1 do
     local event=diagnostics.history[index]
     local row=text(event.kind.."  /  "..event.message)
     row.TextWrapped=true;row.AutomaticSize=Enum.AutomaticSize.Y
    end
   end
  end
  text(Format.label(entry.format).."  /  "..tankName(entry.tankId))
  waitLabel=text(if lobby then "Match found" else "Waiting for players")
  if entry.notice then text(entry.notice) end
  if not lobby then
   button("Cancel Matchmaking",function() publicAct("Cancel") end)
   return
  end
  local selection=lobby.selection
  if selection then
   wrapped(if lobby.phase=="Prepare" then selection.modeName else selection.modeName.."  /  "..selection.worldName)
  elseif lobby.modeName then wrapped(lobby.modeName) end
  local roster={}
  for _,member in lobby.members do
   table.insert(roster,member.name..(if member.team then " ("..member.team..")" else "")..
    (if member.ready then " · Ready" elseif lobby.phase=="Prepare" then " · Preparing" elseif member.accepted then " · Accepted" else " · Waiting"))
  end
  wrapped(table.concat(roster,"   |   "))
  if lobby.modeSkipped then wrapped("Game mode selected automatically. Only one mode is eligible.") end
  if lobby.worldSkipped then wrapped("World selected automatically. "..lobby.worldSkipped) end
  if lobby.phase=="Accept" then
   if not lobby.accepted then button("Accept Match",function() publicAct("Accept",{lobby=lobby.id}) end) end
   button("Decline Match",function() publicAct("Cancel") end)
  elseif lobby.ballot then
   local ballot=lobby.ballot
   wrapped(ballot.voted.." of "..#lobby.members.." participants voted")
   if displayedBallot~=ballot.id then ballotPage=1;displayedBallot=ballot.id end
   local pageSize=4
   local first=(ballotPage-1)*pageSize+1
   local last=math.min(first+pageSize-1,#ballot.candidates)
   for index=first,last do
    local candidate=ballot.candidates[index]
    local caption=(if ballot.selected==index then "✓ " else "")..candidate.name.."  /  "..candidate.total.." votes"
    if candidate.worldName then
     local formats={}
     for _,id in candidate.formats or {} do table.insert(formats,Format.label(id)) end
     caption..="\n"..candidate.worldName..(if candidate.category and candidate.category~="" then "  ·  "..candidate.category else "")
     if #formats>0 then caption..="  ·  "..table.concat(formats,", ") end
    end
    if candidate.rules then
     local rules=candidate.rules
     caption..="\n"..(if rules.weapons==false then "Weapons disabled" elseif rules.equipment then "Allowed weapons  "..rules.equipment else "")..
      (if rules.weaponDamage==false then "  ·  Weapon damage disabled" else "").."  "..
      (if rules.duration and rules.duration>0 then tostring(rules.duration).."s match" elseif rules.scoreLimit and rules.scoreLimit>0 then "Score limit  "..rules.scoreLimit else "")
    end
    local display=table.clone(candidate)
    if display.description then
     local boundary=utf8.offset(display.description,181)
     if boundary then display.description=display.description:sub(1,boundary-1).."…" end
    end
    local control=card(display,caption,function()
     publicAct("Vote",{lobby=lobby.id,phase=lobby.phase,ballot=ballot.id,choice=index})
    end)
    if ballot.selected==index then Style.paintAction(control,"Selection",Palette) end
   end
   if first>1 then button("Previous choices",function() ballotPage-=1;draw() end) end
   if last<#ballot.candidates then button("More choices",function() ballotPage+=1;draw() end) end
   button("Leave Match",function() publicAct("Cancel") end)
  elseif lobby.phase=="Prepare" then
   card(selection.world,selection.worldName)
   if selection.instructions and selection.instructions~="" then wrapped(selection.instructions) end
   if selection.rules.equipment then wrapped("Allowed weapons  /  "..selection.rules.equipment) end
   button(if showPublicRules then "Hide Resolved Rules" else "Show Resolved Rules",function()
    showPublicRules=not showPublicRules
    draw()
   end)
   if showPublicRules then wrapped(rulesText(selection.rules,selection.ruleLabels)) end
   button("Configure in Motor Pool",function()
    if lobby.ready then
     local result,message=publicRequest("Unready",{lobby=lobby.id})
     if not result then if status then status.Text=message end;return end
     public=result
    end
    context.router:navigate("motor_pool",{arenaLobby=lobby.id,tankId=publicTank or entry.tankId,
     selection=selection,deadline=lobby.deadline})
   end)
   if not publicTank or tankName(publicTank)=="Select an owned tank" then publicTank=entry.tankId end
   for _,tank in state.tanks or {} do
    if tank.kind=="Player" then
     button((if publicTank==tank.tankId then "Selected  /  " else "Select ")..tank.name,function()
      if lobby.ready then
       local result,message=publicRequest("Unready",{lobby=lobby.id})
       if not result then if status then status.Text=message end;return end
       public=result
      end
      publicTank=tank.tankId
      draw()
     end)
    end
   end
   button(if lobby.ready then "Confirm Tank Again" else "Confirm Ready",function()
    publicAct("Ready",{lobby=lobby.id,tankId=publicTank})
   end)
   button("Leave Match",function() publicAct("Cancel") end)
  elseif lobby.phase=="Travel" then
   button("Retry Travel",function() publicAct("Retry",{lobby=lobby.id}) end)
  elseif lobby.phase~="Allocating" then
   button("Leave Match",function() publicAct("Cancel") end)
  end
 end
 local landing
 local function openEntry(nextView)
  entryView=nextView
  pickLoaded=false
  if nextView~="Catalog" then catalogLoaded=false end
  draw()
 end
 local function entryAction(verb,payload,errorMessage)
  if entryBusy then return end
  entryBusy=true
  status.Text=if verb=="Create" then "Creating private match…" else "Connecting to match…"
  local response=send(verb,payload)
  entryBusy=false
  if not active then return end
  if response then
   if response.traveling then status.Text="Traveling to match…";return end
   entryView="Home"
   if verb=="Create" then
    choices=if payload and payload.format then nil else send("Choices")
    if not active then return end
   end
   refresh()
  else status.Text=errorMessage end
 end
 local function loadCatalog(verb,payload,individualOnly)
  if entryBusy then return end
  entryBusy=true
  status.Text=if verb=="SavedCatalog" then "Loading saved worlds…" else "Loading published games…"
  catalogResult=send(verb,payload)
  if individualOnly then
   catalogResult=catalogResult or {unavailable=true,games={}}
   local games={}
   if #(catalogResult.games or {})>0 then catalogResult.studioReview=false end
   for _,game in catalogResult.games or {} do
    if game.individualFormat then
     local choice=table.clone(game)
     choice.format=game.individualFormat
     choice.formats={choice.format.format}
     table.insert(games,choice)
    end
   end
   catalogResult.games=games
   catalogResult.individualOnly=true
  end
  entryBusy=false
  if not active then return end
  if not catalogResult and verb=="SavedCatalog" then catalogResult={saved=true,unavailable=true,games={}} end
  catalogLoaded=false
  openEntry("Catalog")
 end
 local back=Controls.button(header,"Back","Secondary",function()
  if entryBusy then return end
  if public and public.joining then publicAct("Cancel") end
  openEntry(if entryView=="PickTank" then "Public" else "Home")
 end)
 back.AnchorPoint=Vector2.new(1,.5)
 back.Position=UDim2.new(1,-Style.spacing.sm,.5,0)
 back.Visible=false
 local function ownedTanks()
  local tanks={}
  for _,tank in state.tanks or {} do if tank.kind=="Player" then table.insert(tanks,tank) end end
  table.sort(tanks,function(a,b) return if a.name==b.name then a.tankId<b.tankId else a.name<b.name end)
  if tankName(publicTank)=="Select an owned tank" then publicTank=tanks[1] and tanks[1].tankId end
  return tanks
 end
 landing=Landing.mount(interior,{
  pick=function() openEntry("PickTank") end,
  selectTank=function(id)
   publicTank=id
   openEntry("Public")
  end,
  configure=function()
   context.router:navigate("motor_pool",{arenaFormat=publicFormat,tankId=publicTank})
  end,
  start=function()
   if entryBusy or (public and public.joining) or not publicTank then return end
   entryBusy=true
   status.Text="Joining "..Format.label(publicFormat).." matchmaking…"
   publicAct("Join",{format=publicFormat,tankId=publicTank})
   if public and public.entry then lastPublicTank=publicTank end
   entryBusy=false
  end,
  preview=function(stage,details,id)
   if not garage then return end
   task.spawn(function()
    local ok,result=pcall(garage.InvokeServer,garage,"ReadOwnedTank",id)
    if not active or not stage:IsDescendantOf(interior) then return end
    if not ok or not result or not result.ok or not result.tank.assembly then stage:Destroy();return end
    local tank=result.tank
    local vehicle=Vehicles.resolve(Vehicles.decodeAssembly(tank.assembly))
    details.Text=tank.name.."\n"..(vehicle.Chassis.VisualClass or tank.model).." · "..vehicle.Mobility.Kind
     .." · "..Catalog[vehicle.Installed.Weapon].DisplayName
    local preview=Preview.new(stage,tank.model,tank.assembly,tank.paint,true)
    stage.Destroying:Once(function() preview:destroy() end)
   end)
  end,
  public=function(format)
   if entryBusy then return end
   publicFormat=format
   openEntry("Public")
   task.spawn(function()
    local snapshot=publicRequest("State",{queueSummary=true})
    if active and entryView=="Public" and not entryBusy and snapshot then public=snapshot;draw() end
   end)
  end,
  back=function() if not entryBusy then openEntry("Home") end end,
  catalog=function() loadCatalog("Catalog") end,
  individual=function() loadCatalog("Catalog",nil,true) end,
  reviewRace=function() loadCatalog("Catalog",{reviewRace=true}) end,
  create=function(game)
   if not game then return end
   local world=game.world or {kind="Game",id=game.id,version=game.version}
   entryAction("Create",{world=world,format=game.format},
    "This match couldn’t be created. Refresh the picker and try again.")
  end,
  saved=function() loadCatalog("SavedCatalog") end,
  join=function(code)
   entryAction("Join",{code=code},"Couldn’t join. Check the code or ask the host for a new invitation.")
  end,
  reconnect=function()
   entryAction("Resume",nil,"Couldn’t reconnect to the match. Try again.")
  end,
 })
 context.scope:add(landing.deactivate)
 landing.root.Visible=false
 draw=function()
  if not active then return end
  local lobby=if public and public.joining then nil else state.lobby
  if lobby then backRoute=if lobby.editor then "world_editor" else "home" end
  editorBack.Visible=backRoute=="world_editor"
  local entry=not lobby and not (public and public.entry and not public.joining)
  local prepare=entry and (entryView=="Public" or entryView=="PickTank")
  back.Visible=prepare
  title.Size=UDim2.new(1,if prepare then -85 else -172,1,0)
  title.Text=if prepare then "Battle Arena - "..Format.label(publicFormat).." Match" else "BATTLE ARENA"
  local home=entry and entryView=="Home"
  header.Visible=not home
  landing.root.Visible=entry
  landing.root.Position=if home then UDim2.fromOffset(0,0) else panel.Position
  landing.root.Size=if home then UDim2.fromScale(1,1) else panel.Size
  panel.Visible=not entry
  if not entry then landing.deactivate() end
  if entry then
   waitLabel=nil
   if entryView=="Catalog" then
    if not catalogLoaded then status=landing.catalog(catalogResult);catalogLoaded=true end
   elseif entryView=="Public" then
    ownedTanks()
    local counts=public and public.waiting
    status=landing.prepare({id=publicTank,name=tankName(publicTank),format=Format.label(publicFormat),
     waiting=if counts then counts[publicFormat] or 0 else nil,
     joining=public and public.joining,notice=public and public.notice})
   elseif entryView=="PickTank" then
    if not pickLoaded then status=landing.pickTank(ownedTanks(),publicTank);pickLoaded=true end
   else status=landing.home(state) end
   return
  end

  local position=panel.CanvasPosition
  for _,child in panel:GetChildren() do if child~=layout and child~=inset then child:Destroy() end end
  waitLabel=nil
  status=text(LocalPlayer:GetAttribute("ArenaTravelStatus") or "")
  if not lobby then
   invitationPage=false
   drawPublic()
   panel.CanvasPosition=position
   return
  end
  local host=lobby.host==LocalPlayer.UserId
  local hostName=tostring(lobby.host)
  for _,member in lobby.members do if member.userId==lobby.host then hostName=member.name end end
  text("Host  /  "..hostName)
  if lobby.world then text("World  /  "..(lobby.world.worldName or lobby.world.name or lobby.world.id)) end
  if lobby.mode then text(lobby.mode.name.."  /  "..Format.label(lobby.format)) end
  if lobby.world and lobby.world.kind=="Game" and lobby.shape then
   local rules=lobby.shape.defaults
   if rules.weapons==false then text("Weapons disabled")
   elseif rules.equipment and rules.equipment~="Any" then text("Allowed weapons  /  "..rules.equipment) end
   if rules.weaponDamage==false then text("Weapon damage disabled") end
  end
  for id,value in lobby.rules do text((lobby.ruleLabels and lobby.ruleLabels[id] or id).."  /  "..tostring(value)) end
  local match=lobby.match
  if match and match.state~="Results" then
   text("Match  /  "..match.state)
   if lobby.travelPending then
    button("Retry Travel",function() act("Resume") end)
    if host then button("Cancel Match",function() act("Leave") end) end
    return
   end
   if match.state~="Waiting" then button("Enter Battlefield",function()
    Grounds.setReturnRoute("competitions")
    local ok,message=Grounds.enterPrivate()
    if not ok then status.Text=message or "Could not join the battlefield." end
   end) end
   if not lobby.remoteMatch then button("Leave Match",function() act("Leave") end) end
   return
  end
  if match then
   local results=text(MatchView.summary(match))
   results.TextWrapped=true;results.AutomaticSize=Enum.AutomaticSize.Y
   results.BackgroundColor3=Palette.Input;Style.text(results,"Body",Palette.TextPrimary)
   if lobby.remoteMatch then
    button("Return to Battle Arena",function() act("Return") end)
    if lobby.publicMatch then button("Queue Again",function() publicAct("QueueAgain") end,"primary") end
    return
   end
   button(if lobby.editor then "Return to World Editor" else "Return to Battle Arena",function()
    if act("Leave") then context.router:navigate(if lobby.editor then "world_editor" else "competitions") end
   end)
  end
  if host then
   if invitationPage then showInvitations(lobby);return end
   button("Invite Players / Get Code",function()
    invitationPage=true
    panel.CanvasPosition=Vector2.zero
    draw()
   end)
   button("Change World or Mode",browseModes)
  end
   if host and choices then
    for _,world in choices.worlds do
     local label=(world.name or world.id).."  /  "..(if world.kind=="Game" then world.worldName
      ..(if world.category and world.category~="" then "  ·  "..world.category else "") else world.kind)
     button(label,function()
      local response,reason=send("World",world)
      if response then act("Choices") else status.Text=reason end
     end)
    end
    for _,mode in choices.modes do
     for id,format in mode.formats do
      local label=mode.name.."  /  "..Format.label(id)
      if format.eligible then button(label,function() act("Format",{id=mode.id,version=mode.version,format=id}) end)
      else
       local issue=text(label.."  /  "..table.concat(format.issues,"; "))
       issue.TextWrapped=true;issue.AutomaticSize=Enum.AutomaticSize.Y
      end
     end
     if lobby.mode and lobby.mode.id==mode.id and lobby.mode.version==mode.version then
      for id,rule in mode.rules do
       local value=lobby.rules[id]
       if value==nil then value=lobby.shape.defaults[id] end
       local caption=rule.label or id
       if rule.kind=="boolean" or rule.kind=="enum" then
        button(caption.."  /  "..tostring(value),function()
         local rules=table.clone(lobby.rules)
         if rule.kind=="boolean" then rules[id]=not value else rules[id]=rule.values[(table.find(rule.values,value) or 0)%#rule.values+1] end
         act("Rules",{rules=rules})
        end)
       else
        text(caption)
        local box=text(tostring(value),"TextBox")
        box.ClearTextOnFocus=false
        box.FocusLost:Connect(function(enter)
         if not enter then return end
         local rules=table.clone(lobby.rules)
         rules[id]=if rule.kind=="integer" or rule.kind=="decimal" then tonumber(box.Text) else box.Text
         act("Rules",{rules=rules})
        end)
       end
      end
     end
    end
   end
  local teams={}
  for team in lobby.shape and lobby.shape.teams or {} do table.insert(teams,team) end
  table.sort(teams)
  if lobby.shape then
   if lobby.shape.maxPlayers then text("Individual slots  /  "..#lobby.members.." of "..lobby.shape.maxPlayers)
   else
    for _,team in teams do
     local used=0
     for _,member in lobby.members do if member.team==team then used+=1 end end
     for _,bot in lobby.bots do if bot.team==team then used+=1 end end
     text(team.." slots  /  "..used.." of "..lobby.shape.teams[team])
    end
   end
  end
  for _,member in lobby.members do
   text(member.name.."  /  "..(member.team or "Individual").."  /  "..(member.tankName or "Choose tank")
    ..(if member.ready then "  /  Ready" else "  /  Preparing"))
   if host and #teams>1 then
    button("Change team for "..member.name,function()
     local index=table.find(teams,member.team) or 0
     act("Team",{userId=member.userId,team=teams[index%#teams+1]})
    end)
   end
  end
  if lobby.shape then
   for _,choice in state.tanks do
    if choice.kind=="Player" then button("Select "..choice.name,function() act("Tank",{id=choice.tankId}) end) end
   end
   button("Configure in Motor Pool",function()
    local tankId
    for _,member in lobby.members do if member.userId==LocalPlayer.UserId then tankId=member.tankId;break end end
    context.router:navigate("motor_pool",{arenaPrivate=true,tankId=tankId})
   end)
   button("Confirm Readiness",function() act("Ready") end,"primary")
  end
  if host then
   for _,bot in lobby.bots do text(bot.kind.."  /  "..bot.tankId.."  /  "..(bot.team or "Individual")) end
   if lobby.shape then
    local groups=if #teams==0 then {false} else teams
    for _,team in groups do
     for _,choice in state.tanks do
      if choice.kind~="Player" then
       button("Add "..choice.name..(if team then " to "..team else ""),function()
        local bots=table.clone(lobby.bots)
        table.insert(bots,{kind=choice.kind,tankId=choice.tankId,team=team or nil})
        act("Bots",{bots=bots})
       end)
      end
     end
    end
    if #lobby.bots>0 then button("Clear Bots",function() act("Bots",{bots={}}) end) end
    button(if match then "Start Rematch" else "Start Match",function() act("Start") end)
   end
  end
  button(if host then "Close Lobby" else "Leave Lobby",function() choices=nil;invitationPage=false;act("Leave") end)
  panel.CanvasPosition=position
 end
 refresh=function()
  local response,message=send("State")
  if not active then return end
  if response then
   state=response
   if not state.lobby or (public and public.joining) then public=publicRequest("State",{queueSummary=entryView=="Public"}) or public end
   draw()
  else
   if not status then status=text(message or "Private Arena is unavailable.") else status.Text=message end
  end
 end
 refresh()
 context.scope:add(LocalPlayer:GetAttributeChangedSignal("ArenaTravelStatus"):Connect(function()
  if status then status.Text=LocalPlayer:GetAttribute("ArenaTravelStatus") or "" end
 end))
 context.scope:add(game:GetService("RunService").Heartbeat:Connect(function()
  if not waitLabel or not public or not public.entry then return end
  local lobby,entry=public.lobby,public.entry
  local now=os.time()
  local phase=if lobby then ({Accept="Match found / Accept",VoteMode="Vote for game",VoteWorld="Vote for world",
   SelectMode="Checking game modes",SelectWorld="Checking worlds",Pin="Finalizing selection",Prepare="Preparing tanks",
   Allocating="Allocating server",Travel="Traveling to match"})[lobby.phase] else "Waiting for players"
  local countdown=if lobby then lobby.deadline elseif entry.fillDeadline then entry.fillDeadline else nil
  local message=phase or "Match found"
  if countdown and not (lobby and (lobby.phase=="Allocating" or lobby.phase=="Travel")) then
   message..=" · "..math.max(0,countdown-now).."s"
  end
  if waitLabel.Text~=message then waitLabel.Text=message end
 end))
 if remote then
  task.spawn(function()
   local racing=false
   while active do
    task.wait(if racing then .5 else 2)
    if not active then break end
    if LocalPlayer:GetAttribute("ArenaQueueAgain") and (not queueAgainAttempt or os.clock()-queueAgainAttempt>=4) then
     queueAgainAttempt=os.clock()
     local result,message=publicRequest("AutoJoin")
     if result or (message and message:find("expired",1,true)) then LocalPlayer:SetAttribute("ArenaQueueAgain",nil) end
     if message and status then status.Text=message end
    end
    local response=send("State")
    if response and active then
     local match=response.lobby and response.lobby.match
     racing=match~=nil and match.race~=nil and match.state~="Results"
     hud.Enabled=match~=nil and match.state~="Results" and playerGui~=nil and playerGui:GetAttribute("BattleWorksGameplayActive")==true
     if hud.Enabled then reading.Text=MatchView.summary(match) end
     MatchView.updateScoreBar(scoreBar,if hud.Enabled then match else nil)
     raceMarker=MatchView.updateRaceMarker(raceMarker,if hud.Enabled then match else nil,playerGui)
     local http=game:GetService("HttpService")
     local function key(data)
      if not data then return "" end
      local lobby=data.lobby
      local match=lobby and lobby.match
      if match and match.state~="Results" then
       lobby=table.clone(lobby)
       lobby.match={state=match.state,id=match.id}
       data=table.clone(data);data.lobby=lobby
      end
      return http:JSONEncode(data)
     end
     local publicState=if not response.lobby or (public and public.joining) then publicRequest("State",{queueSummary=entryView=="Public"}) else nil
     local publicChanged=publicState and key(public)~=key(publicState)
     if not entryBusy and (publicChanged or key(state)~=key(response)) and not game:GetService("UserInputService"):GetFocusedTextBox() then state=response;public=publicState or public;draw() end

    end
   end
  end)
 end
end

return {layout="standard",arenaLobby=true,mount=mount,unmount=function() end}
