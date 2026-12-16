local UI=script.Parent.Parent.Parent.UI
local Shell=script.Parent.Parent.Parent.shell
local Style=require(UI.InteractionStyle)
local Controls=require(UI.Components.Controls)
local Footlocker=require(UI.Components.Footlocker)
local Palette=require(UI.Theme).palettes.Military
local Landing=require(Shell.ArenaLanding)
local PreMatch=require(Shell.ArenaPreMatch)
local Preview=require(Shell.TankInspectionPreview)
local Shared=game.ReplicatedStorage.Shared
local Vehicles=require(Shared.VehicleComponents)
local Catalog=require(Shared.ComponentCatalog)
local lastPublicTank
local Grounds=require(UI.TrainingGrounds)
local MatchView=require(Shell.ArenaMatchView)
local Format=require(Shared.ArenaFormats)
local RuleSummary=require(Shared.ArenaRuleSummary)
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
 local browseLoaded
 local publicType,publicTypeName,browseResult=context.params and context.params.arenaGameType,context.params and context.params.arenaGameTypeName
 local publicFormat,publicTank=(context.params and context.params.arenaFormat) or "one_vs_one",(context.params and context.params.tankId) or lastPublicTank
 local queueAgainAttempt,publicStage,publicEntered,publicEntering,autoEnterAttempt
 local countDisplay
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
 context.scope:add(function() active=false;MatchView.destroyMarker(raceMarker) end)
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
  if result then
   public=result
   if verb=="Cancel" then entryView="Home" end
   refresh()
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
 local touch=game:GetService("UserInputService").TouchEnabled
 local function configureMatchTank(entry,lobby)
  if lobby.ready then
   local result,message=publicRequest("Unready",{lobby=lobby.id})
   if not result then status.Text=message or "Preparation ended.";return end
   public=result
  end
  context.router:navigate("motor_pool",{arenaLobby=lobby.id,tankId=entry.tankId,selection=lobby.selection,deadline=lobby.deadline})
 end
 local landing
 local function openEntry(nextView)
  entryView=nextView
  browseLoaded=false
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
 local drop=Controls.button(header,"Drop From Game","Destructive",function() publicAct("Cancel") end,{touch=touch})
 drop.AnchorPoint=Vector2.new(1,.5)
 drop.Position=UDim2.new(1,-Style.spacing.sm,.5,0)
 drop.Visible=false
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
   context.router:navigate("motor_pool",{arenaFormat=publicFormat,tankId=publicTank,arenaGameType=publicType,arenaGameTypeName=publicTypeName})
  end,
  start=function()
   if entryBusy or (public and public.joining) or not publicTank then return end
   entryBusy=true
   status.Text="Joining "..Format.label(publicFormat).." matchmaking…"
   publicAct("Join",{format=publicFormat,tankId=publicTank,gameTypeId=publicType})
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
  browse=function(format)
   if entryBusy then return end
   entryBusy=true
   local result=publicRequest("Browse",{format=format})
   entryBusy=false
   if not active then return end
   publicFormat,browseResult=format,result
   openEntry("Browse")
  end,
  public=function(format,gameTypeId,gameTypeName)
   if entryBusy then return end
   publicFormat,publicType,publicTypeName=format,gameTypeId,gameTypeName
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
  editorBack.Visible=lobby~=nil and backRoute=="world_editor"
  local entry=not lobby and not (public and public.entry and not public.joining)
  local prepare=entry and (entryView=="Public" or entryView=="PickTank")
  if not lobby and public and public.unavailable then entryView="Home";prepare=false end
  drop.Visible=not lobby and not entry and (not public.lobby or public.lobby.phase~="Travel" and public.lobby.phase~="Allocating")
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
   countDisplay=nil
   if entryView=="Catalog" then
    if not catalogLoaded then status=landing.catalog(catalogResult);catalogLoaded=true end
   elseif entryView=="Browse" then
    if not browseLoaded then status=landing.browse(browseResult,publicFormat);browseLoaded=true end
   elseif entryView=="Public" then
    ownedTanks()
    local counts=public and public.waiting
    status=landing.prepare({id=publicTank,name=tankName(publicTank),format=Format.label(publicFormat)..(if publicTypeName then " · "..publicTypeName else ""),
     waiting=if counts then counts[publicFormat] or 0 else nil,
     joining=public and public.joining,notice=public and public.notice})
   elseif entryView=="PickTank" then
    if not pickLoaded then status=landing.pickTank(ownedTanks(),publicTank);pickLoaded=true end
   else
    status=landing.home(state)
    if public and public.unavailable then status.Text=public.notice or "No eligible published maps are available." end
   end
   return
  end

  local position=panel.CanvasPosition
  for _,child in panel:GetChildren() do if child~=layout and child~=inset then child:Destroy() end end
  countDisplay=nil
  status=text(LocalPlayer:GetAttribute("ArenaTravelStatus") or "")
  local currentStatus=status
  currentStatus.Visible=currentStatus.Text~=""
  currentStatus:GetPropertyChangedSignal("Text"):Connect(function() currentStatus.Visible=currentStatus.Text~="" end)
  if not lobby then
   invitationPage=false
   local current=public.lobby
   local key=if current then current.id..":"..current.phase else public.entry.format
   countDisplay=PreMatch.render(panel,public,state.tanks,{request=publicAct,configure=configureMatchTank,tankName=tankName})
   panel.CanvasPosition=if publicStage==key then position else Vector2.zero
   publicStage=key
   return
  end
  local host=lobby.host==LocalPlayer.UserId
  local hostName=tostring(lobby.host)
  for _,member in lobby.members do if member.userId==lobby.host then hostName=member.name end end
  if not lobby.publicMatch then text("Host  /  "..hostName) end
  if lobby.world then text("World  /  "..(lobby.world.worldName or lobby.world.name or lobby.world.id)) end
  if lobby.mode then text(lobby.mode.name.."  /  "..Format.label(lobby.format)) end
  if not lobby.match then
   local rules=if lobby.world and lobby.world.kind=="Game" and lobby.shape then lobby.shape.defaults else lobby.rules
   for _,line in RuleSummary.lines(rules) do wrapped(line) end
  end
  local match=lobby.match
  if match and match.state~="Results" then
   if lobby.publicMatch then
    Controls.text(panel,"Joining the battlefield","Heading1")
   else text("Match  /  "..match.state) end
   if lobby.travelPending then
    button("Retry Travel",function() act("Resume") end)
    if host then button("Cancel Match",function() act("Leave") end) end
    return
   end
   if match.state~="Waiting" then
    local function enterBattlefield()
     if not active or publicEntering then return end
     publicEntering=true
     Grounds.setReturnRoute("competitions")
     local ok,message=Grounds.enterPrivate()
     publicEntering=false
     if not active then return end
     if ok then publicEntered=match.id else status.Text=message or "Could not join the battlefield." end
    end
    button("Enter Battlefield",enterBattlefield)
    if lobby.publicMatch and publicEntered~=match.id and autoEnterAttempt~=match.id then
     autoEnterAttempt=match.id
     task.defer(function()
      local current=state and state.lobby and state.lobby.match
      if current and current.id==match.id and current.state~="Results" then enterBattlefield() end
     end)
    end
   end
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
    local startDelays={"0 seconds","5 seconds","10 seconds","15 seconds","30 seconds"}
    local delay=lobby.privateStartDelay or 0
    local label=delay.." seconds"
    local index=table.find(startDelays,label)
    if not index then table.insert(startDelays,label);index=#startDelays end
    Controls.dropdown(panel,"Extra wait before start",startDelays,index,function(value)
     act("StartDelay",{seconds=tonumber(value:match("^%d+"))})
    end,touch)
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
 local returning=context.params and context.params.arenaLobby
 if returning and public and public.entry and public.lobby and public.lobby.id==returning and public.lobby.phase=="Prepare"
  and publicTank and publicTank~=public.entry.tankId then
  publicAct("SelectTank",{lobby=returning,tankId=publicTank})
 end
 context.scope:add(LocalPlayer:GetAttributeChangedSignal("ArenaTravelStatus"):Connect(function()
  if status then status.Text=LocalPlayer:GetAttribute("ArenaTravelStatus") or "" end
 end))
 context.scope:add(game:GetService("RunService").Heartbeat:Connect(function()
  if not countDisplay then return end
  local value=tostring(Controls.secondsUntil(countDisplay.deadline))
  if countDisplay.label.Text~=value then countDisplay.label.Text=value end
 end))
 if remote then
  task.spawn(function()
   local liveObjectives=false
   while active do
    task.wait(if liveObjectives then .5 elseif public and public.entry then 1 else 2)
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
     liveObjectives=match~=nil and (match.race~=nil or match.controlClocks~=nil) and match.state~="Results"
     hud.Enabled=match~=nil and match.state~="Results" and playerGui~=nil and playerGui:GetAttribute("BattleWorksGameplayActive")==true
     if hud.Enabled then reading.Text=MatchView.summary(match) end
     local clockHeight=MatchView.updateScoreBar(scoreBar,if hud.Enabled then match else nil) or 0
     hudPanel.Position=UDim2.new(1,-10,0,50+clockHeight)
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
